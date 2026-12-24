/// Invoices & Receipts — retail customer billing (B2C only, owner
/// decision Aug 2026; historical B2B documents still render) —
/// documents with discounts, margins, tax, partial payments and
/// balances. Every document opens into a full detail view with print,
/// PDF, edit and status actions.
library;

import 'widgets/profit_gate.dart';
import '../../core/utils/format.dart';
import 'daily_roe.dart';
import '../../data/fx_api.dart';
import 'fx_payment_dialog.dart';
import '../../data/traveller_lists.dart'
    show ListedTraveller, travellerListApiProvider;
import 'traveller_register.dart';
import 'widgets/search_picker.dart';
import '../../data/safeguards_api.dart';
import '../../data/airports.dart';
import '../../data/document_vault.dart';
import 'documents/document_widgets.dart';
import 'dart:async';
import 'dart:convert' show json;

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseFirestore;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/invoice_pdf.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/admin_api.dart' show nextInvoiceNumber;
import '../../data/doc_numbers.dart';
import '../../data/document_email.dart';
import '../../data/invoice_cancel.dart';
import '../../data/invoice_costs.dart';
import '../../data/invoice_money_move.dart';
import '../../data/invoice_payment.dart'
    show
        invoiceNumberFromReceipt,
        paidOnOf,
        partOfPaymentText,
        receiptDeleteWords,
        voidPartOfPaymentText;
import '../../data/finance_providers.dart'
    show
        docSettingsProvider,
        finTxnsProvider,
        kAccountsReceivableId,
        partiesProvider;
import '../../data/models/cms_models.dart';
import '../../data/models/finance_access.dart';
import '../../data/models/finance_models.dart' show FinTxn, VoucherType;
import '../../data/models/permissions.dart'
    show StaffRole, staffCan, canCost, canSeeProfit;
import '../../data/invoice_service_lines.dart';
import '../../data/invoice_days.dart';
import 'widgets/invoice_days_tag.dart';
import '../../data/models/travel_package.dart';
import '../../data/quotation_agents.dart';
import '../../data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'traveller_invoice.dart' show showBulkInvoiceRefresh;
import 'admin_providers.dart';
import 'agent_statement.dart';
import 'safeguards.dart';
import 'receipt_edit_dialog.dart';
import 'receipt_void_marks.dart';
import 'invoice_duplicates_dialog.dart';
import 'invoice_costs_dialog.dart';
import 'invoice_money_question.dart';
import 'quotation/new_agent_dialog.dart';
import 'quotation/quotation_detail.dart';
import 'receive_payment_dialog.dart';
import 'combined_receipt_dialog.dart';
import 'posted_card.dart'
    show PostedEntry, PostedKind, PostedPlace, postedPayment;
import 'widgets/unsaved_work.dart' show TypedWindow;
import 'excess_allocation_dialog.dart';
import '../../data/invoice_allocation.dart';
import 'traveller_lists.dart';
import 'imported_traveller_picker.dart';
import 'invoice_travel_details.dart';
import 'service_rate_picker.dart';
import '../../data/pricing_basis.dart';
import '../../data/service_posting.dart'
    show ImportedTraveller, linkInvoiceTravellers;
import 'quotation/quotation_profit.dart';
import 'transaction_panel.dart';
import 'invoice_service_form.dart';
import 'uncosted_report.dart';
import 'invoice_posting_queue.dart';
import 'sales_performance.dart';
import 'widgets/fx_convert.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/app_table.dart';
import 'widgets/bulk_send_email_dialog.dart';
import 'widgets/console_components.dart';
import 'widgets/send_email_dialog.dart';

final _fmt = DateFormat('d MMM y');

// Seconds-of-day + a random digit, and the same scheme now mints the
// voucher, journal and file numbers too — see `docNumber`. Identical
// output to the hand-rolled version this replaced, so numbers already
// issued on PDFs keep their exact shape.
String newInvoiceNumber({bool b2b = false}) =>
    docNumber('MF-INV${b2b ? '-B2B' : ''}');

/// A line's quantity as typed: a whole number of at least 1, the one
/// figure both the live total and the save use. Empty is 1; 2.5 and 0
/// are refused (2.5 used to show 2.5 in the total and save 3, and 0.4
/// slipped past the "at least 1" check and saved a Rs 0 line).
({int? qty, String? error}) invoiceQty(String raw) {
  final s = raw.trim().replaceAll(',', '').replaceAll(' ', '');
  if (s.isEmpty) return (qty: 1, error: null);
  final m = RegExp(r'^(\d{1,6})(\.0*)?$').firstMatch(s);
  final n = m == null ? null : int.tryParse(m.group(1)!);
  if (n == null || n < 1) {
    return (
      qty: null,
      error: 'The quantity is a whole number of at least 1, e.g. 1, 2 or 3.'
    );
  }
  return (qty: n, error: null);
}

Color _docColor(InvoiceDoc d) => (d.kind == 'receipt'
        // A voided receipt is grey, like a cancelled invoice (Release 3).
        ? (isVoidReceipt(d) ? StatusTone.idle : StatusTone.good)
        : switch (d.status) {
            'paid' => StatusTone.good,
            'partial' => StatusTone.working,
            'cancelled' => StatusTone.idle,
            _ => StatusTone.waiting,
          })
    .color;

class AdminInvoicesSection extends ConsumerStatefulWidget {
  const AdminInvoicesSection({super.key});

  @override
  ConsumerState<AdminInvoicesSection> createState() =>
      _AdminInvoicesSectionState();
}

class _AdminInvoicesSectionState
    extends ConsumerState<AdminInvoicesSection> {
  String _kind = 'all'; // all | invoice | receipt
  String _status = 'all'; // all | unpaid | partial | paid
  String _party = 'all'; // all | b2c | b2b
  String _emailed = 'all'; // all | never | sent
  String _cost = 'all'; // all | waiting | awaitingApproval | posted
  String _search = '';
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  // A keystroke used to rebuild and re-filter the whole list per
  // character; 250ms of quiet first (the leads screen's pattern).
  void _setSearch(String v) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _search = v);
    });
  }

  Future<void> _exportList(List<InvoiceDoc> list, {required bool csv}) {
    const headers = [
      'Number', 'Kind', 'B2B/B2C', 'Name', 'Agency', 'Phone', 'Email',
      'Dept', 'Category', 'Subtotal', 'Discount', 'Service charges', 'Tax',
      'Total', 'Paid', 'Balance', 'Status', 'Created', 'Paid on' //
    ];
    final rows = [
      for (final d in list)
        [
          d.number, d.kind, d.partyType.toUpperCase(), d.customerName,
          d.agencyName, d.phone, d.email,
          Department.byId(d.dept).label, d.serviceCategory,
          '${d.subtotalPkr}', '${d.discountTotalPkr}', '${d.marginPkr}',
          '${d.taxPkr}', '${d.totalPkr}', '${d.paidPkr}',
          '${d.balancePkr}', d.status,
          d.createdAt == null ? '' : _fmt.format(d.createdAt!),
          if (paidOnOf(d) case final on?) _fmt.format(on) else '',
        ]
    ];
    return csv
        ? exportSheet('mavensfly-invoices.csv', headers, rows)
        : runPdfGuarded(
            () => exportPdf('Invoices & Receipts', headers, rows));
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final invoicesAsync = ref.watch(invoicesProvider);
    return AsyncSection<List<InvoiceDoc>>(
      value: invoicesAsync,
      what: 'the invoices',
      onRetry: () => ref.invalidate(invoicesProvider),
      builder: (loaded) {
        // Which invoices have a cost in the ledger, and which receipts on
        // account were voided: Accounts and the CEO only, the logins that
        // can read it.
        final ledger =
            canPostLedger(me) ? ref.watch(finTxnsProvider).value : null;
        final all = ledger == null ? loaded : withVoidedOnAccount(loaded, ledger);
        var docs = all;
        // Whose papers these are is decided once, where they are read
        // (invoicesProvider): the desk's own and the ones it raised.
        // One row per invoice: its receipts are inside it. A receipt
        // whose invoice is not in the list keeps its own row.
        final receiptsOf = receiptsByInvoice(docs);
        if (_kind != 'all') {
          docs = docs.where((d) => d.kind == _kind).toList(growable: false);
        } else {
          final numbers = {
            for (final d in docs)
              if (d.kind != 'receipt') d.number,
          };
          docs = docs
              .where((d) =>
                  d.kind != 'receipt' ||
                  !numbers.contains(invoiceNumberOfReceipt(d)))
              .toList(growable: false);
        }
        if (_status != 'all') {
          docs = docs
              .where((d) => d.status == _status)
              .toList(growable: false);
        }
        if (_party != 'all') {
          docs = docs
              .where((d) => d.partyType == _party)
              .toList(growable: false);
        }
        // Excess (unallocated) money per account, for the small
        // Excess Amount button on an unpaid invoice row: only that
        // invoice's own agent/customer account, never another's.
        final excessParties =
            ref.watch(partiesProvider).value ?? const [];
        final excessByParty = <String, num>{
          if (ledger != null)
            for (final p in excessParties)
              p.id: excessTotalPkr(p, ledger),
        };
        num excessFor(InvoiceDoc d) {
          if (ledger == null || !_takesMoney(d)) return 0;
          // The account the sale stands on, not a namesake's.
          final party = partyForInvoice(d, excessParties, txns: ledger);
          return party == null ? 0 : (excessByParty[party.id] ?? 0);
        }
        final costStates = ledger == null ? null : costStateByInvoice(ledger);
        final costBills =
            ledger == null ? null : standingCostBills(ledger);
        // The Profit column: the CEO, and whoever the CEO ticked.
        final costTotals =
            ledger == null || !ref.watch(profitReportsVisibleProvider)
                ? null
                : ledgerCostByInvoice(ledger);
        if (_cost != 'all' && costStates != null) {
          docs = docs
              .where((d) => invoiceCostState(d, costStates)?.name == _cost)
              .toList(growable: false);
        }
        // Emailed or not, from the server's send history. A cancelled
        // document cannot be emailed, so it is never "to chase".
        final sentInvoices =
            ref.watch(docEmailSentNumbersProvider(DocEmailKind.invoice)).value;
        final sentReceipts =
            ref.watch(docEmailSentNumbersProvider(DocEmailKind.receipt)).value;
        final emailKnown = sentInvoices != null && sentReceipts != null;
        if (_emailed != 'all' && emailKnown) {
          // A payment has one paper: sent once, all its receipts are sent.
          bool wasSent(InvoiceDoc d) => d.kind != 'receipt'
              ? sentInvoices.contains(d.number)
              : sentReceipts.contains(d.number) ||
                  sentReceipts.contains(d.receiptGroup);
          docs = docs
              .where((d) => _emailed == 'sent'
                  ? wasSent(d)
                  : d.status != 'cancelled' && !wasSent(d))
              .toList(growable: false);
        }
        if (_search.isNotEmpty) {
          final q = _search.toLowerCase();
          // A receipt is found by the number of its payment as well: the one
          // on the paper that was given for all of it. Inside its invoice's
          // row it is that row that is found.
          bool numbered(InvoiceDoc d) =>
              d.number.toLowerCase().contains(q) ||
              d.receiptGroup.toLowerCase().contains(q);
          docs = docs
              .where((d) =>
                  numbered(d) ||
                  d.kind != 'receipt' &&
                      (receiptsOf[d.number]?.any(numbered) ?? false) ||
                  d.customerName.toLowerCase().contains(q) ||
                  d.agencyName.toLowerCase().contains(q) ||
                  d.phone.contains(q))
              .toList(growable: false);
        }
        final invoices =
            all.where((d) => d.kind == 'invoice').toList(growable: false);
        final outstanding = invoices
            .where((d) => d.status != 'cancelled')
            .fold<num>(0, (s, d) => s + (d.balancePkr > 0 ? d.balancePkr : 0));
        // Collected = every receipt, plus the paid amount recorded
        // on invoices that has NO receipt document behind it. The
        // mark-paid flow writes both (a receipt AND invoice.paidPkr),
        // so summing both blindly would double-count; but an invoice
        // paid through the editor's paid field carries paidPkr with
        // no receipt — and "Collected PKR 0" beside a PAID invoice
        // is how the headline lies. Receipts link back to their
        // invoice via relatedNumber (and by the INV→RCP number
        // shape, for any receipt missing the link).
        //
        // Instalment receipts (audit M9) make the old all-or-nothing
        // dedupe wrong: an invoice with an editor advance AND
        // instalment receipts has paidPkr larger than its receipts,
        // and excluding the whole paidPkr would drop the advance
        // from Collected. So the dedupe is per-invoice arithmetic:
        // receipts in full, plus whatever paidPkr exceeds them.
        //
        // A voided receipt (Release 3, L-1) counts nothing: its money is
        // not collected, and Paid on its invoice went down with it.
        //
        // Without the ledger nobody can tell what of the money on account
        // was put on an invoice, where Paid has it already. A login outside
        // Accounts is told what the invoices got, and that the rest is not
        // in the figure; it used to read that money twice.
        var onAccountLeftOut = false;
        final receiptedByInvoice = <String, num>{};
        for (final d in all) {
          if (d.kind != 'receipt' || isVoidReceipt(d)) continue;
          if (ledger == null && d.moneyOnAccount) {
            onAccountLeftOut = true;
            continue;
          }
          final inv = invoiceNumberOfReceipt(d);
          receiptedByInvoice[inv] =
              (receiptedByInvoice[inv] ?? 0) + d.totalPkr;
        }
        // Money on account has its receipt too. Applied to an invoice with
        // Excess Amount it is in Paid there, and is not collected again.
        final appliedByInvoice = ledger == null
            ? const <String, num>{}
            : appliedFromReceipts(all, ledger);
        final collectedTotal = receiptedByInvoice.values
                .fold<num>(0, (s, v) => s + v) +
            invoices
                .where((d) => d.status != 'cancelled')
                .fold<num>(0, (s, d) {
              final unreceipted = money2(d.paidPkr -
                  (receiptedByInvoice[d.number] ?? 0) -
                  (appliedByInvoice[d.number] ?? 0));
              return s + (unreceipted > 0 ? unreceipted : 0);
            });
        // Virtualized: the header is item 0 and each document tile is
        // built only when scrolled into view. The old
        // SingleChildScrollView built EVERY tile eagerly — hundreds of
        // documents, re-done on every keystroke of the search box.
        final header = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionToolbar(
                title: 'Invoices & Receipts',
                subtitle:
                    'Customer billing with payment '
                    'tracking.',
                count: docs.length,
                actions: [
                  // Finance stays with Accounts (owner, 23 Dec): what only
                  // refused a selling desk is not drawn for it. Its money
                  // goes in on the invoice, under Payments and status, and
                  // the rate inside its forms works as before.
                  if (showsFinance(me, FinanceOption.desk)) ...[
                    const DailyRoeButton(),
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-payment-queue'),
                      onPressed: () => showPaymentQueue(context),
                      icon: const Icon(Icons.verified_outlined, size: 16),
                      label: const Text('Payments to verify'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-quotation-work'),
                      onPressed: () => showQuotationWork(context),
                      icon: const Icon(Icons.account_tree_outlined, size: 16),
                      label: const Text('Vendor costs to post'),
                    ),
                  ],
                  if (canEditInvoices(me))
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-bulk-refresh'),
                      onPressed: () => showBulkInvoiceRefresh(context, ref),
                      icon: const Icon(Icons.sync_outlined, size: 16),
                      label: const Text('Refresh booking details'),
                    ),
                  if (canPostLedger(me))
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-uncosted'),
                      onPressed: () => showUncostedReport(context),
                      icon: const Icon(Icons.rule_outlined, size: 16),
                      label: const Text('Services not costed'),
                    ),
                  if (canSeeQuotationProfit(me))
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-quotation-profit'),
                      onPressed: () => showQuotationProfit(context),
                      icon: const Icon(Icons.trending_up, size: 16),
                      label: const Text('Quotation profit'),
                    ),
                  if ((me?.worksAccounts ?? false) ||
                      me?.department == Department.superAdmin ||
                      me?.role == StaffRole.systemAdmin.id)
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-overdue'),
                      onPressed: () => showOverdue(context),
                      icon: const Icon(Icons.schedule_outlined, size: 16),
                      label: const Text('Overdue'),
                    ),
                  // For the others only while something waits for them: a
                  // discount of their own over the limit, or one they may
                  // answer.
                  if (showsFinance(me, FinanceOption.desk) ||
                      (ref.watch(approvalsWaitingProvider).value ?? false))
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-approvals'),
                      onPressed: () => showApprovals(context),
                      icon: const Icon(Icons.verified_outlined, size: 16),
                      label: const Text('Approvals'),
                    ),
                  if (showsFinance(me, FinanceOption.desk)) ...[
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-books'),
                      onPressed: () => showBooks(context),
                      icon: const Icon(Icons.lock_clock_outlined, size: 16),
                      label: const Text('Month-end'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-shared-numbers'),
                      onPressed: () => showInvoiceDuplicates(context),
                      icon: const Icon(Icons.copy_all_outlined, size: 16),
                      label: const Text('Shared numbers'),
                    ),
                  ],
                  OutlinedButton.icon(
                    key: const ValueKey('invoices-agent-statements'),
                    onPressed: () => showAgentStatements(context),
                    icon: const Icon(Icons.account_balance_wallet_outlined,
                        size: 16),
                    label: const Text('Agent statements'),
                  ),
                  if (canSeeSalesPerformance(
                      ref.watch(staffSelfProvider).value))
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-sales-performance'),
                      onPressed: () => showSalesPerformance(context),
                      icon: const Icon(Icons.leaderboard_outlined, size: 16),
                      label: const Text('Sales performance'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _exportList(docs, csv: true),
                    icon: const Icon(Icons.grid_on, size: 16),
                    label: const Text('Excel'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _exportList(docs, csv: false),
                    icon: const Icon(Icons.picture_as_pdf_outlined,
                        size: 16),
                    label: const Text('PDF'),
                  ),
                  if (mayPostReceipts(me))
                    OutlinedButton.icon(
                      key: const ValueKey('invoices-combined-receipt'),
                      onPressed: () => showCombinedReceipt(context),
                      icon: const Icon(Icons.payments_outlined, size: 16),
                      label: const Text('Receive payment'),
                    ),
                  FilledButton.icon(
                    onPressed: () => _newDocument(context),
                    icon: const Icon(Icons.add),
                    label: const Text('New Invoice'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.smd),
              // Accounts and the CEO only; empty for everyone else.
              const InvoicePostingQueue(),
              // Layout restructure (§2.4): the three StatCards
              // collapse into one slim summary bar — same figures,
              // no card chrome per number.
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md, vertical: AppSpace.smd),
                decoration: BoxDecoration(
                  color: cc.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: cc.line),
                  boxShadow: AppShadows.e1,
                ),
                child: Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.sm,
                  children: [
                    // Totals are Accounts' figures. What each invoice still
                    // owes stands on its own row, for everybody. The words
                    // for a login that does not read the ledger wait for the
                    // permissions module, which can hand the totals out.
                    if (showsFinance(me, FinanceOption.totals)) ...[
                      _slimStat('Outstanding', formatPkr(outstanding),
                          color: cc.error),
                      _slimStat('Collected', formatPkr(collectedTotal),
                          color: cc.success,
                          caption: !onAccountLeftOut
                              ? null
                              : canPostLedger(me)
                                  ? 'without money on account yet'
                                  : 'without money on account, which Accounts '
                                      'sees'),
                    ],
                    _slimStat('Invoices', '${invoices.length}',
                        caption: all.length >= 250
                            ? 'within the loaded window'
                            : null),
                    // (B2B documents KPI removed — B2C only. Historical
                    // B2B documents still render and still match the
                    // Party filter.)
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ToolbarSearch(
                    hint: 'Search number / name / phone…',
                    onChanged: _setSearch,
                  ),
                  FilterDropdown<String>(
                    key: const ValueKey('invoice-type-filter'),
                    label: 'Type',
                    value: _kind,
                    items: const ['all', 'invoice', 'receipt'],
                    display: (v) => switch (v) {
                      'invoice' => 'Invoices',
                      'receipt' => 'Receipts',
                      _ => 'All',
                    },
                    onChanged: (v) => setState(() => _kind = v),
                  ),
                  FilterDropdown<String>(
                    label: 'Status',
                    value: _status,
                    items: const [
                      'all', 'unpaid', 'partial', 'paid', 'cancelled'
                    ],
                    // Read by staff, so sentence case, never the raw key.
                    display: (v) => switch (v) {
                      'unpaid' => 'Unpaid',
                      'partial' => 'Partial',
                      'paid' => 'Paid',
                      'cancelled' => 'Cancelled',
                      _ => 'Any',
                    },
                    onChanged: (v) => setState(() => _status = v),
                  ),
                  FilterDropdown<String>(
                    label: 'Party',
                    value: _party,
                    items: const ['all', 'b2c', 'b2b'],
                    display: (v) => switch (v) {
                      'b2c' => 'B2C — Customers',
                      'b2b' => 'B2B — Agents',
                      _ => 'All',
                    },
                    onChanged: (v) => setState(() => _party = v),
                  ),
                  if (costStates != null)
                    FilterDropdown<String>(
                      key: const ValueKey('invoice-cost-filter'),
                      label: 'Cost',
                      value: _cost,
                      items: const [
                        'all', 'waiting', 'awaitingApproval', 'posted'
                      ],
                      display: (v) => switch (v) {
                        'waiting' => 'Waiting for cost',
                        'awaitingApproval' => 'Cost to approve',
                        'posted' => 'Cost posted',
                        _ => 'Any',
                      },
                      onChanged: (v) => setState(() => _cost = v),
                    ),
                  FilterDropdown<String>(
                    key: const ValueKey('invoice-email-filter'),
                    label: 'Email',
                    value: _emailed,
                    items: const ['all', 'never', 'sent'],
                    display: (v) => switch (v) {
                      'never' => 'Never emailed',
                      'sent' => 'Emailed',
                      _ => 'Any',
                    },
                    onChanged: (v) => setState(() => _emailed = v),
                  ),
                  if (_emailed != 'all' && !emailKnown)
                    Text(
                        'Could not read the email history. Showing every '
                        'document.',
                        key: const ValueKey('invoice-email-filter-unknown'),
                        style: AppType.bodySmall(color: cc.warning)),
                ],
              ),
              const SizedBox(height: AppSpace.md),
            ],
          );
        final window = ref.read(invoicesWindowProvider);
        final canWiden = all.length >= window;
        return Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: TablePageColumn(
            children: [
              header,
              // Layout restructure (§2.4): no outer page scroll —
              // the header/KPI/filters above stay pinned and the
              // table owns its scroll with a sticky header + pager.
              Expanded(
                child: AppTable<InvoiceDoc>(
                  stateKey: 'invoices',
                  // Edit, Delete and Open: three compact icons.
                  actionsWidth: 260,
                  rows: docs,
                  rowId: (d) => d.id,
                  columns: invoiceColumns(
                      receiptsOf: receiptsOf,
                      costStates: costStates,
                      costBills: costBills,
                      costTotals: costTotals,
                      // One request for the newest receipts on show.
                      receiptIds: [
                        for (final d in docs)
                          if (d.kind == 'receipt') d.number,
                      ].take(100).toList()),
                  // One search box: the ToolbarSearch above already
                  // filters this list (number, customer, agency,
                  // phone). The table's own would stack a second
                  // near-identical box filtering an already-filtered
                  // list.
                  showSearch: false,
                  initialSortId: 'date',
                  initialAscending: false,
                  stickyHeader: true,
                  exportName: 'mavensfly-invoices',
                  onOpen: (d) => showInvoiceWindow(context, d.id),
                  // The invoice as it stands now, not as it stood when its
                  // row was clicked: money applied or taken off in the
                  // window that opens from here shows at once, on the
                  // phone's sheet as well.
                  quickView: (context, d) => Consumer(
                    builder: (context, ref, _) {
                      final docs = ref.watch(invoicesProvider).value ?? all;
                      final now =
                          docs.where((x) => x.id == d.id).firstOrNull ?? d;
                      final txns = canPostLedger(me)
                          ? ref.watch(finTxnsProvider).value
                          : null;
                      final party = txns == null || !_takesMoney(now)
                          ? null
                          : partyForInvoice(now,
                              ref.watch(partiesProvider).value ?? const [],
                              txns: txns);
                      return _invoicePeek(now,
                          receiptsByInvoice(docs)[now.number] ?? const [], me,
                          excessPkr: party == null
                              ? 0
                              : excessTotalPkr(party, txns!),
                          applied: txns == null || now.kind == 'receipt'
                              ? const []
                              : appliedToInvoice(now.number, txns));
                    },
                  ),
                  // Tick several, send each to its own customer.
                  bulkActions: [
                    if (staffCan(me, 'invoices.print') ||
                        staffCan(me, 'invoices.create') ||
                        staffCan(me, 'invoices.edit'))
                      AppBulkAction<InvoiceDoc>(
                        label: 'Send by email',
                        icon: Icons.outgoing_mail,
                        onRun: (chosen) async {
                          final bank =
                              ref.read(paymentSettingsProvider).value;
                          final settings =
                              ref.read(docSettingsProvider).value;
                          // Several receipts of one payment are one paper,
                          // which is sent once.
                          final papers = {
                            for (final d in chosen.map((d) => _paperOf(ref, d, all)))
                              '${d.kind} ${d.number}': d,
                          };
                          await showBulkSendEmail(context, [
                            for (final d in papers.values)
                              BulkEmailItem(
                                kind: d.kind == 'receipt'
                                    ? DocEmailKind.receipt
                                    : DocEmailKind.invoice,
                                number: d.number,
                                to: d.email,
                                customerName: d.customerName,
                                amountText: formatPkr(d.totalPkr),
                                dueText:
                                    d.kind != 'receipt' && d.balancePkr > 0
                                        ? formatPkr(d.balancePkr)
                                        : '',
                                fileTitle: invoicePdfTitle(d),
                                cancelled: d.status == 'cancelled',
                                buildPdf: () => buildInvoicePdfBytes(d,
                                    bankDetails: bank,
                                    docSettings: settings),
                              ),
                          ]);
                        },
                      ),
                    // Unpaid invoices: one press reminds each customer.
                    if (staffCan(me, 'invoices.print') ||
                        staffCan(me, 'invoices.create') ||
                        staffCan(me, 'invoices.edit'))
                      AppBulkAction<InvoiceDoc>(
                        label: 'Send reminder',
                        icon: Icons.notifications_active_outlined,
                        onRun: (chosen) async {
                          final bank =
                              ref.read(paymentSettingsProvider).value;
                          final settings =
                              ref.read(docSettingsProvider).value;
                          await showBulkSendEmail(
                              context,
                              title: 'Send payment reminders',
                              [
                                for (final d in chosen)
                                  BulkEmailItem(
                                    kind: DocEmailKind.paymentReminder,
                                    number: d.number,
                                    to: d.email,
                                    customerName: d.customerName,
                                    amountText: formatPkr(d.totalPkr),
                                    dueText: formatPkr(d.balancePkr),
                                    fileTitle: invoicePdfTitle(d),
                                    cancelled: d.status == 'cancelled',
                                    blockedReason: d.kind == 'receipt'
                                        ? 'A receipt, nothing due'
                                        : d.balancePkr <= 0
                                            ? 'Nothing due'
                                            : null,
                                    buildPdf: () => buildInvoicePdfBytes(d,
                                        bankDetails: bank,
                                        docSettings: settings),
                                  ),
                              ]);
                        },
                      ),
                  ],
                  rowActions: (context, d) => [
                    if (excessFor(d) > 0)
                      OutlinedButton(
                        key: ValueKey('invoice-excess-${d.number}'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => showExcessAllocation(context, d),
                        child: const Text('Excess Amount',
                            style: TextStyle(fontSize: 11.5)),
                      ),
                    if (d.kind != 'receipt' && canEditInvoices(me))
                      IconButton(
                        key: ValueKey('invoice-edit-${d.number}'),
                        tooltip: 'Edit invoice',
                        constraints: const BoxConstraints(
                            minWidth: 32, minHeight: 32),
                        padding: EdgeInsets.zero,
                        icon: Icon(Icons.edit_outlined,
                            size: 17, color: cc.textSecondary),
                        onPressed: () => showInvoiceEditor(
                            context, ProviderScope.containerOf(context),
                            existing: d, partyType: d.partyType),
                      ),
                    // Deleting is the CEO's alone; the server refuses
                    // everyone else, so nobody else is shown the button.
                    if (me?.department == Department.superAdmin)
                    IconButton(
                      tooltip: 'Delete',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.delete_outline,
                          size: 17, color: cc.textTertiary),
                      onPressed: () => _confirmDeleteDoc(context, d),
                    ),
                  ],
                  emptyTitle: canWiden
                      ? 'Not among the newest $window papers'
                      : 'No documents yet',
                  emptyHint: canWiden
                      ? 'Older papers are not in this list yet. Press '
                          'Load older below, then search again.'
                      : 'Create your first invoice — receipts '
                          'are issued automatically when payments are '
                          'recorded.',
                ),
              ),
              if (canWiden)
                Center(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: AppSpace.smd),
                    child: OutlinedButton.icon(
                      onPressed: () => ref
                          .read(invoicesWindowProvider.notifier)
                          .widen(),
                      icon: const Icon(Icons.history, size: 16),
                      label: Text('Load older (showing newest $window)'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// One number in the slim summary bar (layout restructure §2.4):
  /// label + tabular value, no card chrome.
  Widget _slimStat(String label, String value,
      {Color? color, String? caption}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label.toUpperCase(),
            style: AppType.eyebrow(color: cc.textTertiary)
                .copyWith(fontSize: 10.5, letterSpacing: 1.1)),
        Text(value,
            style: AppType.h2(color: color).copyWith(
                fontSize: 20,
                height: 1.1,
                fontFeatures: const [FontFeature.tabularFigures()])),
        if (caption != null)
          Text(caption,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 11)),
      ],
    );
  }

  /// Delete a document AND the ledger entries it auto-posted.
  ///
  /// Moved off `_InvoiceTile` when the list became a table, and moved
  /// WHOLE: a document deleted alone leaves its sale voucher inflating
  /// receivables forever, and the confirmation says so. The generic
  /// table confirm would have said "Delete 1 row?" — accurate and
  /// useless. This is the one place a bespoke dialog earns its keep.
  Future<void> _confirmDeleteDoc(
      BuildContext context, InvoiceDoc doc) async {
    final isReceipt = doc.kind == 'receipt';
    // What stays in the books, from the ledger as loaded: the question
    // promised that everything goes, while a refund or the receipts stay.
    final stays = isReceipt
        ? null
        : invoiceDeleteWords(doc, ref.read(finTxnsProvider).value);
    // One part of a payment: what stands on the others stays.
    final note = isReceipt ? removedPartNote(ref, doc) : stays?.note;
    final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Delete ${isReceipt ? 'receipt' : 'invoice'} '
                '${doc.number}?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${doc.customerName.isEmpty ? 'Unnamed' : doc.customerName}'
                    ' · ${formatPkr(doc.totalPkr)}'),
                const SizedBox(height: 8),
                Text(isReceipt ? receiptDeleteWords(doc) : stays!.words),
                if (note != null) ...[
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Text(
                      note,
                      key: const ValueKey('delete-note'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep it')),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style:
                    FilledButton.styleFrom(backgroundColor: cc.error),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok || !context.mounted) return;
    try {
      // What the deletion left alone is said as well: with two invoices
      // under one number, Paid stays as it is on both (a note that was
      // only logged before). On the page it is the red bar.
      final vouchers = await ref.read(adminRepoProvider).deleteInvoiceDoc(
          doc,
          said: (note) =>
              showFailure(context.mounted ? context : null, note));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Deleted ${doc.number} and $vouchers auto '
                'ledger entr${vouchers == 1 ? 'y' : 'ies'}.')));
      }
    } catch (e) {
      // /invoices and /finTxns allow deletes for the Super Admin only.
      // Naming the signed-in account makes the fix obvious.
      final who = FirebaseAuth.instance.currentUser?.email ?? 'nobody';
      await showFailure(
          context.mounted ? context : null,
          e is StateError
              ? e.message
              : 'Delete failed: ${failureText(e)} — you are signed in as '
                  '$who; deleting financial documents needs the Super '
                  'Admin account.',
          duration: failureTime(e));
    }
  }

  /// Whether Excess Amount can be applied to an invoice at all.
  static bool _takesMoney(InvoiceDoc d) =>
      d.kind != 'receipt' && d.status != 'cancelled' && d.balancePkr > 0;

  /// One amount received on an invoice, in its peek: a receipt, or money
  /// applied with Excess Amount. Pressing it opens where it came from.
  Widget _peekMoney(
          {required Key key,
          required IconData icon,
          required String text,
          required num amountPkr,
          required VoidCallback onTap,
          bool voided = false}) =>
      InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Icon(icon, size: 15,
                color: voided ? cc.textTertiary : cc.success),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: AppType.bodyDense())),
            // A voided receipt's money is struck through: it counts nowhere.
            Text(formatPkr(amountPkr),
                style: AppType.bodyDense().copyWith(
                    fontWeight: FontWeight.w700,
                    color: voided ? cc.textTertiary : null,
                    decoration: voided ? TextDecoration.lineThrough : null)),
            Icon(Icons.chevron_right, size: 16, color: cc.textTertiary),
          ]),
        ),
      );

  /// The peek: what is owed, and on what, without opening the document.
  /// [excessPkr] is the money on its account that is waiting to be
  /// applied, [applied] what was applied to it (Accounts and the CEO).
  Widget _invoicePeek(
          InvoiceDoc d, List<InvoiceDoc> receipts, StaffMember? me,
          {num excessPkr = 0, List<AppliedMoney> applied = const []}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(d.number, style: AppType.h3().copyWith(fontSize: 15)),
          Text(
              d.agencyName.isNotEmpty ? d.agencyName : d.customerName,
              style: AppType.labelSmall()),
          const SizedBox(height: AppSpace.sm),
          StatusPill(docStatusLabel(d), _docColor(d)),
          if (invoiceDaysTags(d).isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            InvoiceDaysTags(d),
          ],
          const SizedBox(height: AppSpace.sm),
          // formatPkr, not a raw interpolation: the peek showed
          // "PKR 101000" while the table beside it showed
          // "PKR 101,000" — one money shape everywhere.
          if (d.isForeign)
            DetailRow('Issued in',
                '${d.currency} ${MoneyFormat().format(d.totalFx)} '
                'at 1 ${d.currency} = PKR ${d.fxRate}'),
          DetailRow('Total', formatPkr(d.totalPkr)),
          DetailRow('Paid', formatPkr(d.paidPkr)),
          DetailRow('Outstanding', formatPkr(d.balancePkr)),
          DetailRow('Category', invoiceCategoryLabel(d.dept)),
          if ((d.paymentMethod ?? '').isNotEmpty)
            DetailRow('Paid by', d.paymentMethod!),
          if (d.againstText.isNotEmpty) DetailRow('Related', d.againstText),
          const SizedBox(height: AppSpace.sm),
          Text('${d.items.length} line'
              '${d.items.length == 1 ? '' : 's'}',
              style: AppType.labelSmall()
                  .copyWith(fontWeight: FontWeight.w700)),
          for (final it in d.items.take(6))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• ${it.title} — ${formatPkr(it.totalPkr)}',
                  style: AppType.bodyDense()),
            ),
          if (d.kind != 'receipt') ...[
            const SizedBox(height: AppSpace.md),
            // The live receipts are counted; a voided one stays listed,
            // marked VOID, and counts nowhere (Release 3, L-1).
            Text(
                receipts.isEmpty
                    ? 'No receipt yet'
                    : receiptCountLabel(receipts),
                key: const ValueKey('invoice-peek-receipts'),
                style: AppType.labelSmall()
                    .copyWith(fontWeight: FontWeight.w700)),
            for (final r in receipts)
              _peekMoney(
                key: ValueKey('invoice-peek-receipt-${r.number}'),
                icon: Icons.receipt_long_outlined,
                text: '${r.number}${isVoidReceipt(r) ? ' · VOID' : ''}\n'
                    '${r.createdAt == null ? '' : _fmt.format(r.createdAt!)}'
                    '${(r.paymentMethod ?? '').isEmpty ? '' : ' · ${r.paymentMethod}'}',
                amountPkr: r.totalPkr,
                voided: isVoidReceipt(r),
                onTap: () => showInvoiceWindow(context, r.id),
              ),
            for (final a in applied)
              _peekMoney(
                key: ValueKey('invoice-peek-applied-${a.txn.id}'),
                icon: Icons.account_balance_wallet_outlined,
                text: '${a.txn.refNo.isEmpty ? excessLabel(a.txn) : a.txn.refNo}\n'
                    '${a.credited ? 'Credited' : 'Applied'} with Excess Amount'
                    '${a.txn.voided ? ' · voucher void' : ''}',
                amountPkr: a.amountPkr,
                onTap: () => showExcessAllocation(context, d),
              ),
            // Only when there is money to apply, as the row's own button.
            if (excessPkr > 0)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: OutlinedButton.icon(
                  key: const ValueKey('invoice-peek-excess'),
                  icon: const Icon(Icons.account_balance_wallet_outlined,
                      size: 16),
                  label: const Text('Excess Amount'),
                  onPressed: () => showExcessAllocation(context, d),
                ),
              ),
            if (canEditInvoices(me))
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: OutlinedButton.icon(
                  key: const ValueKey('invoice-peek-edit'),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit invoice'),
                  onPressed: () => showInvoiceEditor(
                      context, ProviderScope.containerOf(context),
                      existing: d, partyType: d.partyType),
                ),
              ),
          ],
        ],
      );

  /// Creation goes straight to a B2C invoice.
  ///
  /// There used to be a two-button chooser here (B2C or B2B) — removed
  /// with the rest of the trade surface when the owner declared the
  /// business B2C only (Aug 2026). Existing B2B documents keep
  /// rendering in the list, the filter and the PDFs: the workflow is
  /// gone, the records are not.
  void _newDocument(BuildContext context) {
    showInvoiceEditor(context, ProviderScope.containerOf(context),
        partyType: 'b2c');
  }

}


/// What an invoice is for. Staff choose a category, never a
/// department: the category decides the sales account it posts to.
const kInvoiceCategories = <String, String>{
  'umrah': 'Umrah / Hajj',
  'visas': 'Visa',
  'hotels': 'Hotel',
  'ticketing': 'Air ticket',
  'transport': 'Transport',
  'tours': 'Tour',
};

/// The category printed for a stored invoice.
String invoiceCategoryLabel(String dept) =>
    kInvoiceCategories[dept] ?? 'Other';

/// The category a ready service form belongs to.
String categoryOfService(InvoiceService s) => switch (s) {
      InvoiceService.airTicket => 'ticketing',
      InvoiceService.hotel => 'hotels',
      InvoiceService.visa => 'visas',
      InvoiceService.transport => 'transport',
      InvoiceService.umrahPackage => 'umrah',
    };

/// The invoice number a receipt was issued against; '' for money on
/// account, whose number still has the shape of the invoice it was on.
String invoiceNumberOfReceipt(InvoiceDoc d) {
  if (d.moneyOnAccount) return '';
  return (d.relatedNumber ?? '').isNotEmpty
      ? d.relatedNumber!
      : invoiceNumberFromReceipt(d.number);
}

/// Receipts by the number of their invoice, oldest first.
Map<String, List<InvoiceDoc>> receiptsByInvoice(Iterable<InvoiceDoc> all) {
  final out = <String, List<InvoiceDoc>>{};
  for (final d in all) {
    if (d.kind != 'receipt') continue;
    (out[invoiceNumberOfReceipt(d)] ??= []).add(d);
  }
  for (final l in out.values) {
    l.sort((a, b) => (a.createdAt ?? DateTime(2000))
        .compareTo(b.createdAt ?? DateTime(2000)));
  }
  return out;
}

/// Who may write a receipt into the books: Accounts and the CEO. The
/// ledger refuses everybody else.
bool mayPostReceipts(StaffMember? me) =>
    showsFinance(me, FinanceOption.post);

/// Who may change an invoice: the desk that sells, Accounts, the CEO.
bool canEditInvoices(StaffMember? me) =>
    me != null &&
    (me.department == Department.superAdmin ||
        me.worksAccounts ||
        staffCan(me, 'invoices.edit') ||
        staffCan(me, 'invoices.create'));

/// The Accounts document columns.
///
/// This is the money surface, so the rules are stricter than elsewhere:
/// every figure is numeric (right-aligned, tabular figures, so a column
/// of money lines up on the decimal) and every one of them declares a
/// `sortKey`, because a total sorted as text puts 9,000 above 480,000.
///
/// `Outstanding` is `balancePkr` — the model's own derivation, not a
/// second subtraction written here. Two places computing what a
/// customer owes is how a statement and an invoice come to disagree.
///
/// [costStates] is given for Accounts and the CEO only: it adds the
/// Cost column, which says whether the invoice's cost is in the ledger.
List<AppColumn<InvoiceDoc>> invoiceColumns(
        {Map<String, InvoiceCostState>? costStates,
        Map<String, List<FinTxn>>? costBills,

        /// Posted vendor cost by invoice number; adds the Profit column.
        Map<String, num>? costTotals,

        /// Each invoice's receipts; when given, a column counts them.
        Map<String, List<InvoiceDoc>>? receiptsOf,

        /// The receipts on show; when given, each one's file status is
        /// a column (Receipt Not Attached, Receipt Uploaded, …).
        List<String> receiptIds = const []}) =>
    [
      AppColumn(
        id: 'number',
        label: 'Number',
        flex: 2,
        text: (d) => d.number,
      ),
      AppColumn(
        id: 'kind',
        label: 'Type',
        width: 96,
        // Hidden until asked for, like the other tables' secondary
        // columns: with every fixed column showing the set needs 730px
        // and the Number and Customer columns had nothing left at
        // laptop width with the quick-peek open.
        hiddenByDefault: true,
        text: (d) => d.kind == 'receipt' ? 'Receipt' : 'Invoice',
      ),
      AppColumn(
        id: 'customer',
        label: 'Customer',
        flex: 3,
        text: (d) =>
            d.agencyName.isNotEmpty ? d.agencyName : d.customerName,
      ),
      // The days this invoice was for (owner, 22 Dec): a small tag
      // beside the invoice — stay days from its dates/nights, visa
      // days from the duration entered — so costing is added
      // knowing how many days the visa/tour was. No dates and no
      // duration on the invoice, no tag: nothing is invented.
      AppColumn(
        id: 'days',
        label: 'Days',
        width: 138,
        text: (d) =>
            invoiceDaysTags(d).map((t) => t.label).join(' '),
        sortKey: (d) {
          final tags = invoiceDaysTags(d);
          return tags.isEmpty ? 0 : tags.first.days;
        },
        cell: (context, d) => Align(
          alignment: Alignment.centerLeft,
          child: InvoiceDaysTags(d),
        ),
      ),
      AppColumn(
        id: 'date',
        label: 'Raised',
        width: 104,
        text: (d) => d.createdAt == null
            ? '—'
            : DateFormat('d MMM yyyy').format(d.createdAt!),
        sortKey: (d) => d.createdAt?.millisecondsSinceEpoch ?? 0,
      ),
      AppColumn(
        id: 'total',
        label: 'Total (PKR)',
        width: 116,
        numeric: true,
        text: (d) => '${d.totalPkr}',
        sortKey: (d) => d.totalPkr,
        // rs(): the console's one money shape. The raw text stays
        // for search/sort/export; only the rendered cell formats.
        cell: (context, d) => WholeFigure(
          rs(d.totalPkr),
          style: AppType.bodyDense(color: cc.textPrimary).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      AppColumn(
        id: 'paid',
        label: 'Paid (PKR)',
        width: 112,
        // Reads with Total + Outstanding — visible by default
        // (2026-12-06 sweep; was hidden).
        numeric: true,
        text: (d) => '${d.paidPkr}',
        sortKey: (d) => d.paidPkr,
        cell: (context, d) => WholeFigure(
          rs(d.paidPkr),
          style: AppType.bodyDense(color: cc.textPrimary).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      AppColumn(
        id: 'outstanding',
        label: 'Outstanding',
        width: 116,
        numeric: true,
        // The model's own balance. Subtracting again here is how two
        // screens come to disagree about what somebody owes.
        text: (d) => '${d.balancePkr}',
        sortKey: (d) => d.balancePkr,
        cell: (context, d) => WholeFigure(
          rs(d.balancePkr),
          style: AppType.bodyDense(color: cc.textPrimary).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      AppColumn(
        id: 'status',
        label: 'Status',
        width: 110,
        text: (d) => d.kind == 'receipt'
            ? (isVoidReceipt(d) ? 'void' : 'receipt')
            : d.status,
        cell: (context, d) => StatusPill(docStatusLabel(d), _docColor(d)),
      ),
      if (costStates != null)
        AppColumn(
          id: 'cost',
          label: 'Cost',
          width: 150,
          text: (d) => invoiceCostState(d, costStates)?.label ?? '',
          sortKey: (d) => invoiceCostState(d, costStates)?.index ?? -1,
          cell: (context, d) {
            final state = invoiceCostState(d, costStates);
            if (state == null) return const SizedBox.shrink();
            final p = d.items.isEmpty
                ? null
                : costProgress(d, costBills?[d.number] ?? const []);
            return Tooltip(
              message: p == null
                  ? state.meaning
                  : '${state.meaning}. ${p.done} of ${p.of} services '
                      'on this invoice have a vendor cost.',
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: StatusPill(
                  state.label,
                  switch (state) {
                    InvoiceCostState.posted => StatusTone.good,
                    InvoiceCostState.awaitingApproval => StatusTone.working,
                    InvoiceCostState.waiting => StatusTone.waiting,
                  }
                      .color,
                  key: ValueKey('invoice-cost-${d.number}'))),
                if (p != null) ...[
                  const SizedBox(width: 6),
                  Text('${p.done}/${p.of}',
                      key: ValueKey('invoice-cost-progress-${d.number}'),
                      style: AppType.bodySmall(
                              color: p.done >= p.of
                                  ? cc.success
                                  : cc.warning)
                          .copyWith(fontWeight: FontWeight.w700)),
                ],
              ]),
            );
          },
        ),
      if (costTotals != null)
        AppColumn(
          id: 'profit',
          label: 'Profit',
          width: 132,
          numeric: true,
          searchable: false,
          text: (d) {
            final p = invoiceProfit(d, costTotals, costBills);
            return p == null ? '' : '${p.pkr}';
          },
          sortKey: (d) => invoiceProfit(d, costTotals, costBills)?.pkr ?? -1000000000000,
          cell: (context, d) {
            if (d.kind != 'invoice' || d.status == 'cancelled') {
              return const SizedBox.shrink();
            }
            final p = invoiceProfit(d, costTotals, costBills);
            if (p == null) {
              return Text('Not costed',
                  key: ValueKey('invoice-profit-${d.number}'),
                  style: AppType.bodySmall(color: cc.textTertiary));
            }
            final weak = p.pkr < 0 || p.percent < 5;
            final colour = p.pkr < 0
                ? cc.error
                : weak
                    ? cc.warning
                    : cc.success;
            return Tooltip(
              message: 'Sale ${formatPkr(d.revenuePkr)} less vendor cost '
                  '${formatPkr(d.revenuePkr - p.pkr)}'
                  '${p.partial ? '. Some services have no cost yet, so '
                      'this will fall.' : ''}',
              child: Column(
                  key: ValueKey('invoice-profit-${d.number}'),
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(formatPkr(p.pkr),
                        style: AppType.bodySmall(color: colour)
                            .copyWith(fontWeight: FontWeight.w700)),
                    Text(
                        p.partial
                            ? 'cost incomplete'
                            : '${p.percent.toStringAsFixed(1)}% margin',
                        style: AppType.bodySmall(
                                color: p.partial ? cc.warning : cc.textTertiary)
                            .copyWith(fontSize: 10.5)),
                  ]),
            );
          },
        ),
      AppColumn(
        id: 'dept',
        label: 'Category',
        flex: 2,
        hiddenByDefault: true,
        text: (d) => invoiceCategoryLabel(d.dept),
      ),
      AppColumn(
        id: 'phone',
        label: 'Phone',
        flex: 2,
        hiddenByDefault: true,
        text: (d) => d.phone,
      ),
      AppColumn(
        id: 'method',
        label: 'Paid by',
        hiddenByDefault: true,
        text: (d) => d.paymentMethod ?? '',
      ),
      if (receiptsOf != null)
        AppColumn(
          id: 'receipts',
          label: 'Receipts',
          width: 150,
          searchable: false,
          // The live receipts are counted; a voided one counts nowhere
          // (Release 3, L-1).
          text: (d) => d.kind == 'receipt'
              ? ''
              : '${liveReceipts(receiptsOf[d.number] ?? const []).length}',
          cell: (context, d) {
            final receipts = receiptsOf[d.number] ?? const <InvoiceDoc>[];
            final n = liveReceipts(receipts).length;
            if (d.kind == 'receipt') return const SizedBox.shrink();
            return Align(
              alignment: Alignment.centerLeft,
              child: StatusPill.tone(receiptCountLabel(receipts),
                  n == 0 ? StatusTone.waiting : StatusTone.good,
                  key: ValueKey('invoice-receipts-${d.number}')),
            );
          },
        ),
      if (receiptIds.isNotEmpty)
      AppColumn(
        id: 'file',
        label: 'Receipt file',
        width: 170,
        searchable: false,
        text: (d) => '',
        cell: (context, d) => d.kind != 'receipt'
            ? const SizedBox.shrink()
            : DocStatusCell(linkType: 'receipt', id: d.number, ids: receiptIds),
      ),
      AppColumn(
        id: 'related',
        label: 'Related',
        flex: 2,
        hiddenByDefault: true,
        text: (d) => d.againstText,
      ),
    ];


/// What is printed and sent for [doc]: of a receipt the paper of the whole
/// payment it is a part of ([receiptPaper]). A selling desk, which sees its own
/// part only, gets the paper of that part.
InvoiceDoc _paperOf(WidgetRef ref, InvoiceDoc doc, Iterable<InvoiceDoc> all) =>
    doc.kind != 'receipt' || !seesEveryPaper(ref)
        ? doc
        : receiptPaper(doc, all,
            voided: voidedReceipts(ref), ledger: ledgerInHand(ref));

/// Whether [me] sends an invoice or a receipt to its customer.
bool maySendPapers(StaffMember? me) =>
    staffCan(me, 'invoices.print') ||
    staffCan(me, 'invoices.create') ||
    staffCan(me, 'invoices.edit');

/// Sends [paper] on WhatsApp to its customer, with the words for it. [of] is
/// the document it is the paper of, when that is another.
Future<void> sendPaperOnWhatsapp(BuildContext context, InvoiceDoc paper,
    {InvoiceDoc? of,
    Map<String, dynamic>? bankDetails,
    Map<String, dynamic>? docSettings}) {
  final doc = of ?? paper;
  final isReceipt = doc.kind == 'receipt';
  return sendOnWhatsapp(
    context,
    phone: doc.phone,
    label: '${isReceipt ? 'Receipt' : 'Invoice'} ${paper.number}',
    message: 'Assalam o Alaikum ${doc.customerName},\n'
        '${isReceipt ? 'Your receipt' : 'Your invoice'} '
        '${paper.number} for ${formatPkr(paper.totalPkr)} is attached.'
        '${!isReceipt && doc.balancePkr > 0 ? ' Balance due: ${formatPkr(doc.balancePkr)}.' : ''}'
        '\nThank you, MavensFLY.',
    filename: '${paper.number}.pdf',
    buildPdf: () => buildInvoicePdfBytes(paper,
        bankDetails: bankDetails, docSettings: docSettings),
  );
}

/// The same by e-mail: the window for it opens, filled in.
Future<void> sendPaperByEmail(BuildContext context, InvoiceDoc paper,
    {InvoiceDoc? of,
    Map<String, dynamic>? bankDetails,
    Map<String, dynamic>? docSettings}) {
  final doc = of ?? paper;
  final isReceipt = doc.kind == 'receipt';
  return showSendDocumentEmail(
    context,
    kind: isReceipt ? DocEmailKind.receipt : DocEmailKind.invoice,
    number: paper.number,
    to: doc.email,
    customerName: doc.customerName,
    amountText: formatPkr(paper.totalPkr),
    dueText: !isReceipt && doc.balancePkr > 0 ? formatPkr(doc.balancePkr) : '',
    fileTitle: invoicePdfTitle(paper),
    buildPdf: () => buildInvoicePdfBytes(paper,
        bankDetails: bankDetails, docSettings: docSettings),
  );
}

/// Opens the full view of the document with the id [docId].
Future<void> showInvoiceWindow(BuildContext context, String docId) =>
    showDialog<void>(
        context: context, builder: (_) => _InvoiceDetailDialog(docId: docId));

/// Full document view — opens on click, with every action in one place.
class _InvoiceDetailDialog extends ConsumerStatefulWidget {
  const _InvoiceDetailDialog({required this.docId});

  final String docId;

  @override
  ConsumerState<_InvoiceDetailDialog> createState() =>
      _InvoiceDetailDialogState();
}

class _InvoiceDetailDialogState
    extends ConsumerState<_InvoiceDetailDialog> {
  // Busy flags live in State, not in build: this dialog watches the
  // invoices stream, so a build-local flag reset on every emission
  // and re-enabled Mark paid mid-write (audit P-04).
  bool _recordingPayment = false;
  bool _deleting = false;
  bool _cancelling = false;

  /// One thing at a time: while a payment is being taken, a cancellation
  /// or a deletion runs, the other money buttons are off. A second tap on
  /// Record payment used to land on Delete behind the closing form.
  bool get _busy => _recordingPayment || _deleting || _cancelling;

  @override
  Widget build(BuildContext context) {
    // Watch the live list so edits/status changes refresh in place.
    final me = ref.watch(staffSelfProvider).value;
    final all = withVoidedOnAccount(
        ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[],
        canPostLedger(me)
            ? ref.watch(finTxnsProvider).value ?? const <FinTxn>[]
            : const <FinTxn>[]);
    final matches = all.where((d) => d.id == widget.docId);
    if (matches.isEmpty) return const SizedBox.shrink();
    final doc = matches.first;
    final repo = ref.read(adminRepoProvider);
    // Posting a receipt is Accounts' work (and the CEO's): the ledger
    // refuses everybody else. A selling desk submits the payment for
    // verification under Payments and status.
    final postsReceipts = mayPostReceipts(me);
    final bank = ref.watch(paymentSettingsProvider).value;
    final settings = ref.watch(docSettingsProvider).value;
    final isReceipt = doc.kind == 'receipt';
    final paper = _paperOf(ref, doc, all);
    final window = AlertDialog(
      title: Row(children: [
        Expanded(
            child: Text(
                isReceipt ? 'Official Receipt' : 'Invoice',
                style: AppType.h2Page())),
        StatusPill(docStatusLabel(doc), _docColor(doc)),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 560),
        // Totals pinned below the scroll (the editor's live-totals
        // grammar): on a long document the Balance sat below the
        // fold while Mark paid waited in the actions. Same
        // _totalRow figures, new position — display only.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
              if (invoiceDaysTags(doc).isNotEmpty) ...[
                InvoiceDaysTags(doc),
                const SizedBox(height: AppSpace.sm),
              ],
              if (isReceipt)
                ReadFirst(
                    isVoidReceipt(doc)
                        ? voidPartOfPaymentText(
                            doc, otherParts(ref, doc, gone: true),
                            stands: otherParts(ref, doc))
                        : partOfPaymentText(doc, otherParts(ref, doc)),
                    key: const ValueKey('receipt-part-of')),
              DetailRow('Number', doc.number),
              DetailRow('Type',
                  doc.isB2b ? 'B2B — Travel Agent' : 'B2C — Customer'),
              DetailRow(
                  doc.isB2b ? 'Agent name' : 'Customer name',
                  doc.customerName),
              DetailRow('Agency', doc.agencyName),
              DetailRow('Phone', doc.phone),
              DetailRow('Email', doc.email),
              DetailRow('Category', invoiceCategoryLabel(doc.dept)),
              DetailRow('Service details', doc.serviceCategory),
              DetailRow('Created',
                  _fmt.format(doc.createdAt ?? DateTime.now())),
              if (paidOnOf(doc) case final on?)
                DetailRow('Paid on', _fmt.format(on)),
              DetailRow('Payment method', doc.paymentMethod ?? ''),
              if (isReceipt && doc.currency != 'PKR' && doc.totalFx > 0)
                DetailRow('Received in',
                    '${doc.currency} ${doc.totalFx} at ${doc.fxRate} = PKR ${doc.paidPkr}'),
              DetailRow('Against invoice', doc.againstText),
              const Divider(height: AppSpace.lg * 2),
              Text('LINE ITEMS',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.sm),
              for (final item in doc.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  // Title and price side by side; on a phone the price
                  // (never broken across lines) sits under the title,
                  // where at 320 it overflowed the row.
                  child: _lineItem(
                      Text(withCityNames(item.title),
                          style: AppType.bodySmall()
                              .copyWith(color: cc.textPrimary)),
                      Text(
                          // A line priced in SAR says its SAR price: its
                          // rupees are qty × SAR × rate, rounded once.
                          doc.isForeign && item.unitFx > 0
                              ? '${item.qty} × ${doc.currency} '
                                  '${MoneyFormat().format(item.unitFx)}'
                                  '  =  ${formatPkr(item.totalPkr)}'
                              : '${item.qty} × ${formatPkr(item.unitPkr)}'
                                  '  =  ${formatPkr(item.totalPkr)}',
                          key: ValueKey('invoice-line-price-${item.title}'),
                          softWrap: false,
                          style: AppType.bodySmall().copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                      compact: context.isNarrow),
                ),
              if (doc.notes.isNotEmpty) ...[
                const SizedBox(height: AppSpace.sm),
                DetailRow('Notes', doc.notes),
              ],
              const SizedBox(height: AppSpace.sm),
              // The file status is its own: a receipt posted with no
              // file reads "Receipt Not Attached" and is still posted.
              DocumentsButton(
                  link: DocLink(isReceipt ? 'receipt' : 'invoice', doc.number,
                      '${doc.number} · ${doc.customerName}'),
                  category: isReceipt ? 'receipt' : 'invoice',
                  title: isReceipt ? 'Receipt files' : 'Invoice files',
                  partyName: doc.customerName),
              if (doc.terms.isNotEmpty) DetailRow('Terms', doc.terms),
              // A cancelled invoice is not sent; a voided receipt may be
              // (its paper says VOID RECEIPT), so its history stays too.
              if ((isReceipt || doc.status != 'cancelled') &&
                  (staffCan(me, 'invoices.print') ||
                      staffCan(me, 'invoices.create') ||
                      staffCan(me, 'invoices.edit'))) ...[
                const SizedBox(height: AppSpace.sm),
                DocEmailHistory(
                    kind: isReceipt
                        ? DocEmailKind.receipt
                        : DocEmailKind.invoice,
                    number: paper.number),
                // Before 24 Dec 2026 a share of a payment went out by itself.
                if (paper.number != doc.number) ...[
                  const SizedBox(height: AppSpace.xs),
                  DocEmailHistory(
                      kind: DocEmailKind.receipt,
                      number: doc.number,
                      title: 'SENT AS ${doc.number}',
                      hideWhenEmpty: true),
                ],
                if (!isReceipt) ...[
                  const SizedBox(height: AppSpace.xs),
                  DocEmailHistory(
                      kind: DocEmailKind.paymentReminder,
                      number: doc.number,
                      title: 'REMINDERS SENT',
                      hideWhenEmpty: true),
                ],
              ],
                  ],
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: AppSpace.smd),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: cc.line)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _totalRow('Subtotal', doc.subtotalPkr),
                  if (doc.discountTotalPkr > 0)
                    _totalRow('Discount'
                        '${doc.discountPct > 0 ? ' (${doc.discountPct}% + flat)' : ''}',
                        -doc.discountTotalPkr),
                  if (doc.marginPkr > 0)
                    _totalRow('Service charges', doc.marginPkr),
                  if (doc.taxPkr > 0) _totalRow('Tax / fees', doc.taxPkr),
                  _totalRow('Total', doc.totalPkr, bold: true),
                  if (!isReceipt) ...[
                    _totalRow('Paid', doc.paidPkr),
                    _totalRow('Balance', doc.balancePkr,
                        bold: true,
                        color: doc.balancePkr > 0
                            ? cc.error
                            : cc.success),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        // The icon tools as ONE action: AlertDialog.actions is an
        // OverflowBar, which on a phone stacks every child on its own
        // line — fifteen lines of footer under a document. In a Wrap
        // they share a line and give way only when they must. The Wrap
        // is held to the document's width, or it would stretch the
        // dialog to the screen's edge.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: dialogWidth(context, 560)),
          child: Wrap(
          key: const ValueKey('invoice-detail-tools'),
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
        IconButton(
          key: const ValueKey('invoice-preview-pdf'),
          tooltip: 'Preview the PDF',
          icon: const Icon(Icons.visibility_outlined),
          onPressed: () => runPdfGuarded(
              () => previewInvoicePdf(paper,
                  bankDetails: bank, docSettings: settings),
              label: 'PDF for ${doc.number}'),
        ),
        IconButton(
          tooltip: 'Print / download PDF',
          icon: const Icon(Icons.picture_as_pdf_outlined),
          // A failed render used to die as an unhandled async error —
          // the operator pressed Print, nothing appeared, and nothing
          // said why. Surface it.
          onPressed: () async {
            try {
              await printInvoicePdf(paper,
                  bankDetails: bank, docSettings: settings);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(failureBar(
                    'Could not prepare the PDF for ${doc.number}: $e'));
              }
            }
          },
        ),
        // Send the same PDF by email. An invoice or a receipt; a
        // cancelled invoice is not sent to a customer. A voided receipt
        // still goes out (Release 3, P15): its paper says VOID RECEIPT.
        if ((isReceipt || doc.status != 'cancelled') && maySendPapers(me))
          IconButton(
            key: const ValueKey('invoice-send-whatsapp'),
            tooltip: 'Send on WhatsApp',
            icon: const Icon(Icons.chat_outlined),
            onPressed: () => sendPaperOnWhatsapp(context, paper,
                of: doc, bankDetails: bank, docSettings: settings),
          ),
        IconButton(
          key: const ValueKey('invoice-history'),
          tooltip: 'History: who changed what',
          icon: const Icon(Icons.history),
          onPressed: () => showRecordHistory(context,
              recordId: doc.id, number: doc.number),
        ),
        if ((isReceipt || doc.status != 'cancelled') && maySendPapers(me))
          IconButton(
            key: const ValueKey('invoice-send-email'),
            tooltip: 'Send by email',
            icon: const Icon(Icons.outgoing_mail),
            onPressed: () => sendPaperByEmail(context, paper,
                of: doc, bankDetails: bank, docSettings: settings),
          ),
        // A courteous reminder for an invoice with a balance still due.
        if (!isReceipt &&
            doc.status != 'cancelled' &&
            doc.balancePkr > 0 &&
            (staffCan(me, 'invoices.print') ||
                staffCan(me, 'invoices.create') ||
                staffCan(me, 'invoices.edit')))
          IconButton(
            key: const ValueKey('invoice-send-reminder'),
            tooltip: 'Send payment reminder',
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () => showSendDocumentEmail(
              context,
              kind: DocEmailKind.paymentReminder,
              number: doc.number,
              to: doc.email,
              customerName: doc.customerName,
              amountText: formatPkr(doc.totalPkr),
              dueText: formatPkr(doc.balancePkr),
              fileTitle: invoicePdfTitle(doc),
              buildPdf: () => buildInvoicePdfBytes(doc,
                  bankDetails: bank, docSettings: settings),
            ),
          ),
        IconButton(
          tooltip: 'Export this document to Excel',
          icon: const Icon(Icons.grid_on),
          onPressed: () => exportSheet(
            '${doc.number}.csv',
            const ['Item', 'Qty', 'Unit PKR', 'Total PKR'],
            [
              for (final i in doc.items)
                [i.title, '${i.qty}', '${money2(i.unitPkr)}', '${i.totalPkr}'],
              ['Subtotal', '', '', '${doc.subtotalPkr}'],
              ['Discount', '', '', '-${doc.discountTotalPkr}'],
              ['Service charges', '', '', '${doc.marginPkr}'],
              ['Tax', '', '', '${doc.taxPkr}'],
              ['Total', '', '', '${doc.totalPkr}'],
              ['Paid', '', '', '${doc.paidPkr}'],
              ['Balance', '', '', '${doc.balancePkr}'],
            ],
          ),
        ),
          ],
          ),
        ),
        // The named actions, Close last, as one more Wrap for the same
        // reason: on a phone they stacked seven lines deep.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: dialogWidth(context, 560)),
          child: Wrap(
          key: const ValueKey('invoice-detail-actions'),
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          children: [
        if (!isReceipt)
          TextButton.icon(
            key: const ValueKey('invoice-transaction'),
            icon: const Icon(Icons.verified_outlined, size: 16),
            label: const Text('Payments and status'),
            onPressed: () => showTransaction(context, doc),
          ),
        if (!isReceipt && doc.quotationNumber.isNotEmpty)
          TextButton.icon(
            key: const ValueKey('invoice-quotation-record'),
            icon: const Icon(Icons.account_tree_outlined, size: 16),
            label: const Text('Quotation record'),
            onPressed: () => showQuotationDetail(context, doc.quotationNumber),
          ),
        // Accounts and the CEO: the vendor and actual cost of this sale.
        if (!isReceipt &&
            canAllocateCosts(ref.watch(staffSelfProvider).value))
          TextButton.icon(
            key: const ValueKey('invoice-costs'),
            icon: const Icon(Icons.price_change_outlined, size: 16),
            label: const Text('Costs and vendors'),
            onPressed: () => showInvoiceCosts(context, doc),
          ),
        // A receipt is money in the cash book: Accounts and the CEO
        // correct it. One that was voided is not edited (Release 3, P15):
        // its entry is void and the editor refuses it; the button says why.
        if (isReceipt && postsReceipts)
          Tooltip(
            message: isVoidReceipt(doc)
                ? 'This receipt was voided. Nothing on it can change; '
                    'record the money again as a new receipt.'
                : '',
            child: OutlinedButton.icon(
              key: const ValueKey('receipt-detail-edit'),
              label: const Text('Edit'),
              icon: const Icon(Icons.edit_outlined, size: 16),
              onPressed: isVoidReceipt(doc)
                  ? null
                  : () => showReceiptEditor(context, ref, doc),
            ),
          ),
        if (!isReceipt && canEditInvoices(me))
          OutlinedButton.icon(
            key: const ValueKey('invoice-detail-edit'),
            label: const Text('Edit'),
            icon: const Icon(Icons.edit_outlined, size: 16),
            onPressed: () {
              Navigator.pop(context);
              showInvoiceEditor(
                  context, ProviderScope.containerOf(context),
                  existing: doc, partyType: doc.partyType);
            },
          ),
        // `status != 'paid'` alone showed this on a CANCELLED invoice —
        // and a cancelled-with-refund invoice has nothing outstanding,
        // so pressing it posted a receipt for the full total against
        // money that had been given back. The repo refuses both cases
        // now; the button stops offering them.
        //
        // Record payment (audit M9) sits beside Mark paid on the same
        // conditions: Mark paid settles the whole balance in one
        // receipt; Record payment receipts ONE instalment — amount,
        // date, method, reference — through the same posting path.
        // An invoice in SAR or USD is paid in that currency: today's
        // rate and the exchange difference are posted with it.
        if (!isReceipt &&
            postsReceipts &&
            doc.isForeign &&
            doc.status != 'paid' &&
            doc.status != 'cancelled' &&
            doc.balancePkr > 0)
          FilledButton.icon(
            key: const ValueKey('invoice-fx-payment'),
            icon: const Icon(Icons.currency_exchange, size: 16),
            label: Text('Receive payment (${doc.currency})'),
            onPressed: () async {
              final place = PostedPlace.of(context);
              await showForeignPayment(context, doc, onPosted: (posted) {
                // The figures here are from before it.
                if (context.mounted) Navigator.pop(context);
                unawaited(place.show(posted));
              });
            },
          ),
        if (!isReceipt &&
            postsReceipts &&
            !doc.isForeign &&
            doc.status != 'paid' &&
            doc.status != 'cancelled' &&
            doc.balancePkr > 0)
          // The one way to take money on an invoice: part or whole,
          // with its date, cash or bank account, currency and rate.
          // The one-press "Mark paid" that asked none of that is gone.
          FilledButton.icon(
            icon: const Icon(Icons.payments_outlined, size: 16),
            label: Text(_recordingPayment
                ? 'Recording…'
                : 'Receive payment'),
            onPressed: _busy
                ? null
                : () async {
                    if (_busy) return;
                    setState(() => _recordingPayment = true);
                    try {
                      final place = PostedPlace.of(context);
                      final posted = await _takePaymentOn(
                          context, ProviderScope.containerOf(context), doc);
                      if (posted == null) return;
                      var (:entry, :receipt) = posted;
                      // The money is posted at this point. The
                      // receipt PDF is attempted BEFORE the dialog
                      // closes, and a render failure is reported by
                      // name — the same contract as Mark paid. A whole
                      // payment's paper is made from its card.
                      if (receipt != null) {
                        try {
                          await printInvoicePdf(receipt,
                              bankDetails: bank, docSettings: settings);
                        } catch (e) {
                          entry = entry.warning(
                              'Payment recorded and receipt '
                              '${receipt.number} is posted, but its '
                              'PDF could not be prepared — reprint '
                              'it from the list. ($e)');
                        }
                      }
                      // The figures here are from before it.
                      if (context.mounted) Navigator.pop(context);
                      unawaited(place.show(entry));
                    } finally {
                      if (mounted) {
                        setState(() => _recordingPayment = false);
                      }
                    }
                  },
          ),
        // §7: cancel + refund is a first-class B2C money path — voids
        // the ledger vouchers (audit trail stays) instead of deleting,
        // and returns received money through a proper refund posting.
        // Cancelling voids the invoice's vouchers, which the rules
        // allow on the finance `void` (or approve) right — the same
        // right the Void button in Vouchers is offered on.
        if (!isReceipt &&
            doc.status != 'cancelled' &&
            ref.watch(finPermsProvider).can('void'))
          TextButton.icon(
            icon: Icon(Icons.block_outlined,
                size: 15, color: cc.error),
            label: Text(_cancelling ? 'Cancelling…' : 'Cancel invoice',
                style: TextStyle(color: cc.error)),
            onPressed: _busy ? null : () => _cancelInvoice(context, doc, repo),
          ),
        if (me?.department == Department.superAdmin)
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    if (_busy) return;
                    // What stays in the books is said, from the ledger as
                    // loaded: a refund, or the receipts as a credit.
                    final stays = isReceipt
                        ? null
                        : invoiceDeleteWords(
                            doc, ref.read(finTxnsProvider).value);
                    // One part of a payment: what stands on the others
                    // stays too.
                    final part = isReceipt
                        ? removedPartNote(ref, doc)
                        : null;
                    final ok = await confirmDialog(context,
                        title: 'Delete ${doc.number}?',
                        message:
                            '${doc.customerName.isEmpty ? 'Unnamed' : doc.customerName}'
                            ' · ${formatPkr(doc.totalPkr)}. '
                            '${isReceipt ? receiptDeleteWords(doc) : stays!.words}',
                        note: part ?? stays?.note,
                        maxWidth: part == null ? double.infinity : 520);
                    if (!ok || !context.mounted) return;
                    // deleteInvoiceDoc, same as the list tile: it sweeps the
                    // 'AUTO ·' vouchers with the document. The old
                    // deleteInvoice(id) here removed only the document and
                    // left orphaned vouchers inflating the ledger.
                    // Handled like the list path (audit H-10): the
                    // bare await here died silently on a denial,
                    // leaving the operator guessing whether anything
                    // was deleted.
                    final messenger = ScaffoldMessenger.of(context);
                    setState(() => _deleting = true);
                    try {
                      // With two invoices under one number, Paid stays as
                      // it is on both: said on top of this window before
                      // it closes (a bar would lie behind it), not only
                      // logged.
                      String? note;
                      final vouchers = await repo.deleteInvoiceDoc(doc,
                          said: (words) => note = words);
                      final leftAlone = note;
                      if (leftAlone != null && context.mounted) {
                        await showFailure(context, leftAlone,
                            messenger: messenger);
                      }
                      messenger.showSnackBar(SnackBar(
                          content: Text('Deleted ${doc.number} and '
                              '$vouchers auto ledger '
                              'entr${vouchers == 1 ? 'y' : 'ies'}.')));
                      if (context.mounted) Navigator.pop(context);
                    } catch (e) {
                      // /invoices and /finTxns allow deletes for the
                      // Super Admin only. Naming the signed-in
                      // account makes the fix obvious. Said in a
                      // window on top: this window hid the bar.
                      final who = FirebaseAuth
                              .instance.currentUser?.email ??
                          'nobody';
                      await showFailure(
                          context.mounted ? context : null,
                          e is StateError
                              ? e.message
                              : 'Delete failed: ${failureText(e)} — you '
                                  'are signed in as $who; deleting '
                                  'financial documents needs the Super '
                                  'Admin account.',
                          messenger: messenger,
                          duration: failureTime(e));
                    } finally {
                      if (mounted) setState(() => _deleting = false);
                    }
                  },
            child: Text(_deleting ? 'Deleting…' : 'Delete',
                style: TextStyle(color: cc.error)),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
          ],
          ),
        ),
      ],
    );
    return inOneScrollWhenLow(context, window);
  }

  /// Cancel invoice: asked first, then the refund waits for approval when
  /// it is over the limit, else it is posted. Off while it works; a
  /// refusal is said in a window on top of this one.
  Future<void> _cancelInvoice(
      BuildContext context, InvoiceDoc doc, AdminRepo repo) async {
    if (_busy) return;
    final refundable = doc.paidPkr > 0;
    final ok = await confirmDialog(context,
        title: 'Cancel ${doc.number}?',
        // The accounts named here must be the accounts the
        // posting actually uses. This said "Sales Refunds →
        // Cash" long after the entry stopped touching Sales
        // Refunds: debiting it as well as voiding the sale
        // voucher would reverse the revenue TWICE, so the
        // refund debits the RECEIVABLE instead. An accountant
        // reading the old wording went looking for a Sales
        // Refunds line that does not exist, and came away
        // with the wrong idea of what a cancellation does.
        message: cancelQuestionText(doc),
        confirmLabel: 'Cancel invoice');
    if (!ok || !context.mounted) return;
    // Off, and "Cancelling…", from the answer on: nothing is cancelling
    // while the question stands (as Delete does it).
    setState(() => _cancelling = true);
    try {
      if (refundable) {
        final Books books;
        try {
          books = await fetchBooks();
        } catch (e) {
          await showFailure(
              context.mounted ? context : null,
              'Not cancelled: the approval limit could not be '
              'checked. ${failureText(e)}');
          return;
        }
        if (!context.mounted) return;
        if (await queueIfOverLimit(context,
            books: books,
            type: 'refund',
            amountPkr: doc.paidPkr,
            recordId: doc.id,
            number: doc.number,
            summary: 'Refund of ${formatPkr(doc.paidPkr)} on '
                '${doc.number} for ${doc.customerName}',
            payload: {
              'docId': doc.id,
              'doc': doc.toMap(),
              'refundPkr': money2(doc.paidPkr),
            })) {
          return;
        }
        if (!context.mounted) return;
      }
      final done = await runGuarded(
          context,
          () => repo.cancelInvoiceDoc(doc,
              refund: refundable, refundPkr: doc.paidPkr),
          success: '${doc.number} cancelled'
              '${refundable ? ' — refund posted' : ''}.');
      if (done && context.mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  /// One line item: [title] with [price] beside it, or under it on a
  /// phone ([compact]). There the price is made smaller where the line
  /// is too short for it: cut off, "PKR 17,58" is a wrong figure.
  Widget _lineItem(Widget title, Widget price, {required bool compact}) =>
      compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                title,
                Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(fit: BoxFit.scaleDown, child: price)),
              ],
            )
          : Row(children: [Expanded(child: title), price]);

  Widget _totalRow(String label, num amount,
      {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        const Spacer(),
        Text('$label:  ',
            style: AppType.bodySmall().copyWith(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
        SizedBox(
          width: 120,
          child: WholeFigure(formatPkr(amount),
              style: (bold ? AppType.h3() : AppType.bodySmall())
                  .copyWith(
                      fontSize: bold ? 14 : 12,
                      color: color ??
                          (bold
                              ? cc.textPrimary
                              : cc.textSecondary),
                      fontFeatures: const [
                        FontFeature.tabularFigures()
                      ])),
        ),
      ]),
    );
  }
}

/// `a`, `a and b`, `a, b and c`.
String _andList(List<String> parts) => parts.length < 2
    ? parts.join()
    : '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';

/// What the ledger holds as paid back on [invoiceNumber]: its live refund
/// entries, `<number>-REFUND` and `-REFUND-2`, `-REFUND-3` … when the
/// money stood in more than one account.
num refundedPkrOf(String invoiceNumber, Iterable<FinTxn> txns) {
  final first = '$invoiceNumber-REFUND';
  num sum = 0;
  for (final t in txns) {
    if (t.voided || t.voucher != VoucherType.payment) continue;
    if (t.refNo == first || t.refNo.startsWith('$first-')) sum += t.amountPkr;
  }
  return money2(sum);
}

/// The delete question of an invoice, true to what deleting does with the
/// books as loaded ([txns]; null when this login cannot read the ledger).
///
/// A cancelled invoice whose money was paid back: its receipt and its
/// refund stay, so nothing in the account or the bank moves. Any other
/// invoice with receipts: the receipts stay, and until something uses them
/// they are a credit on the account. The question used to promise that
/// receivables go back to what they were, which was the opposite. [note]
/// is that second sentence, for the bold line under the question.
({String words, String? note}) invoiceDeleteWords(
    InvoiceDoc doc, Iterable<FinTxn>? txns) {
  final refunded = txns == null ? 0 : refundedPkrOf(doc.number, txns);
  if (doc.status == 'cancelled' && refunded > 0) {
    return (
      words: '${doc.number} was cancelled and ${rs(refunded)} was paid back. '
          'Deleting it removes the invoice and its sale and tax entries. The '
          'receipt and the refund stay in the books, so the account and the '
          'bank do not change.',
      note: null,
    );
  }
  // What stays: the receipts' own ledger entries; the advance goes with
  // the invoice. Without the ledger, Paid is the nearest figure.
  final credit = txns == null
      ? money2(doc.paidPkr)
      : ownMoneyOf(doc.number, txns).receiptsPkr;
  final who = doc.customerName.isEmpty ? 'the customer' : doc.customerName;
  return (
    words: 'This is permanent. The document AND the ledger entries it '
        'auto-posted are removed together — receivables and revenue go back '
        'to what they were before it existed. Entries an accountant posted '
        'by hand are not touched.',
    note: credit > 0
        ? 'Its receipts stay in the books as a credit of ${rs(credit)} on '
            "$who's account: each receipt is a separate document in this "
            'list and stays until you delete it too.'
        : null,
  );
}

/// The question before an invoice is cancelled. [refunds] is what each
/// money account pays back (what the cancel rules' refundPlan gives), when
/// the caller has it; without it, the one amount Paid stands at, from the
/// account of the invoice's last method.
String cancelQuestionText(InvoiceDoc doc,
    {List<({String account, num amountPkr})>? refunds}) {
  if (doc.paidPkr <= 0) {
    return 'Its ledger vouchers are voided. The document stays on file '
        'marked CANCELLED.';
  }
  if (refunds != null && refunds.isNotEmpty) {
    return 'Its sale vouchers are voided and the money received is paid '
        'back to ${doc.customerName} (Accounts Receivable), dated today: '
        '${_andList([for (final r in refunds) '${rs(r.amountPkr)} from ${r.account}'])}. '
        'The receipts for the money received stay on the record.';
  }
  return 'Its sale vouchers are voided and a refund of ${rs(doc.paidPkr)} '
      'is posted back to ${doc.customerName} (Accounts Receivable › '
      '${cashAccountNameFor(doc.paymentMethod)}), dated today. The receipt '
      'for the money received stays on the record.';
}

/// Sends the receipt files picked with a payment, once the payment is
/// posted. Answers what to say; '' when no file was picked.
Future<String> attachReceiptFiles(BuildContext context, DocumentVaultApi api,
        List<PickedDoc> files, InvoiceDoc receipt, InvoiceDoc invoice) =>
    uploadDocumentsFor(context, api, files,
        category: 'receipt',
        link: DocLink('receipt', receipt.number,
            '${receipt.number} · ${invoice.customerName}'),
        bookingId: invoice.number,
        partyName: invoice.customerName,
        paymentId: receipt.number);

/// Receives one payment against [doc]: asks the amount and posts the
/// receipt through the one receipt path while the form is still open. A
/// posting that is refused or fails is said in the form, which keeps
/// everything typed (receive_payment_dialog.dart).
///
/// Answers what was posted, for its card, and its receipt; the receipt is
/// null when the window for a whole payment took it. Null when nothing was
/// posted.
Future<({PostedEntry entry, InvoiceDoc? receipt})?> _takePaymentOn(
    BuildContext context, ProviderContainer books, InvoiceDoc doc) async {
  InvoiceDoc? posted;
  PostedEntry? whole;
  final repo = books.read(adminRepoProvider);
  final payment =
      await askInvoicePayment(context, doc, post: (p, invoice) async {
    posted = await repo.recordInvoicePayment(
      invoice,
      amountPkr: p.amountPkr,
      currency: p.currency,
      fxRate: p.fxRate,
      amountFx: p.amountFx,
      method: p.method,
      paidAt: p.paidAt,
      reference: p.reference,
      accountId: p.accountId,
      payerName: p.payerName,
      remarks: p.remarks,
    );
  }, onWholePayment: (entry) => whole = entry);
  if (payment == null) return null;
  final receipt = posted;
  if (receipt == null) {
    final entry = whole;
    return entry == null ? null : (entry: entry, receipt: null);
  }
  // The payment is posted. Its receipt file is a separate matter: a
  // file that cannot be sent leaves the payment exactly as it is.
  final files = payment.attachments.isNotEmpty && context.mounted
      ? await attachReceiptFiles(context, books.read(documentVaultProvider),
          payment.attachments, receipt, doc)
      : '';
  final perms = books.read(finPermsProvider);
  return (
    entry: postedPayment(
      [receipt],
      number: receipt.number,
      by: perms.email,
      approved: perms.can('approve'),
      accountId: payment.accountId,
      accountName: payment.accountName,
      from: (id: doc.agentId, name: doc.customerName),
    ).saying(files),
    receipt: receipt,
  );
}

/// [_takePaymentOn] from a page: what was posted is said on a card there,
/// which this waits for.
Future<void> receivePaymentOn(
    BuildContext context, WidgetRef ref, InvoiceDoc doc) async {
  final place = PostedPlace.of(context);
  final posted =
      await _takePaymentOn(context, ProviderScope.containerOf(context), doc);
  if (posted != null) await place.show(posted.entry);
}

/// The id of the invoice that has [number], null when there is none. A press
/// whose answer never came may have saved it: pressed again, it is finished
/// under that id and not saved a second time.
Future<String?> savedInvoiceId(ProviderContainer books, String number) async {
  String? among(Iterable<InvoiceDoc> docs) => docs
      .where((d) => d.kind == 'invoice' && d.number == number)
      .firstOrNull
      ?.id;
  final known = among(books.read(invoicesProvider).value ?? const []);
  if (known != null) return known;
  try {
    final got = await FirebaseFirestore.instance
        .collection('invoices')
        .where('number', isEqualTo: number)
        .get();
    return among([for (final d in got.docs) InvoiceDoc.fromMap(d.id, d.data())]);
  } on FirebaseException catch (e) {
    // A selling desk may not ask for a number: its own list knew it, or not.
    if (e.code == 'permission-denied') return null;
    rethrow;
  }
}

/// What to post after an invoice: what the button for it says, and its window.
typedef NextToPost = ({String label, void Function(BuildContext context) open});

/// Invoice editor — also used by the Leads screen (prefilled) and
/// by quotation -> invoice conversion (H3, 2026-12-07: full lines +
/// discount prefilled from a saved quotation; staff still review
/// and press Save — nothing posts until they do).
/// [partyType] chooses the B2C/B2B field set.
///
/// Takes a [ProviderContainer], not a WidgetRef: the editor only
/// READS providers (staff self, repo), and the quotation screens
/// that now open it are plain StatefulWidgets with no WidgetRef of
/// their own — they pass `ProviderScope.containerOf(context)`.
///
/// A new invoice ends in its card, a correction in a message. [onSaved] runs
/// once it is saved, and what it answers went wrong beside it: the card says
/// so. [next] is the next one to post after this, asked for then; without it
/// the card offers another new invoice.
Future<void> showInvoiceEditor(
    BuildContext context, ProviderContainer container,
    {InvoiceDoc? existing,
    String partyType = 'b2c',
    String? prefillName,
    String? prefillPhone,
    String? prefillDept,
    String? prefillItem,
    String? prefillEmail,
    String? prefillAgency,
    String? prefillCategory,
    String prefillAgentId = '',
    num? prefillDiscountPkr,
    String? prefillNotes,
    List<InvoiceItem>? prefillItems,
    List<InvoiceItem>? appendItems,
    String quotationNumber = '',
    String bookingNumber = '',
    String prefillCurrency = 'PKR',
    Future<String?> Function(InvoiceDoc saved)? onSaved,
    NextToPost? Function()? next}) async {
  final place = PostedPlace.of(context);
  final me = container.read(staffSelfProvider).value;
  var isB2b = (existing?.partyType ?? partyType) == 'b2b';
  // The agent accounts, from the server: the accounts themselves are
  // closed to the selling desks. Asked once, when B2B is first shown.
  Future<List<QuotationAgent>>? agentsFuture;
  Future<List<QuotationAgent>>? customersFuture;
  // The saved agent account the invoice posts to; '' when typed.
  var agentId = existing?.agentId ?? prefillAgentId;
  // Who deals with this customer: the invoice counts for them in
  // Sales performance. A salesperson files under their own login;
  // Accounts, the manager and the CEO may choose anyone.
  var dealtBy = invoiceOwner(existing, me);
  final mayChooseDealer = me != null &&
      (me.department == Department.superAdmin ||
          me.worksAccounts ||
          me.role == StaffRole.systemAdmin.id);
  var agentLinkedName = existing?.agentId.isNotEmpty == true
      ? existing!.customerName
      : prefillAgentId.isNotEmpty
          ? (prefillName ?? '')
          : '';
  // The Umrah packages uploaded in the system, for the package form.
  var umrahPackages = const <TravelPackage>[];
  unawaited(container.read(packagesProvider.future).then((all) {
    umrahPackages = [
      for (final p in all)
        if (p.category == PackageCategory.umrah) p,
    ];
  }).catchError((_) {}));
  // Minted ONCE per dialog, not once per press. The number used to be
  // generated inside onPressed, so a failed save (see saveInvoice)
  // followed by a retry minted a second number and `col.add` created a
  // second DOCUMENT — the invoice list filled with near-duplicates of
  // one sale. Holding both the number and the id here makes every
  // retry an update of the same invoice.
  //
  // New invoices ask the server allocator first
  // (POST /admin/next-invoice-number → MF-INV-YYYYMMDD-NNNN,
  // collision-proof daily sequence). Any failure — endpoint down,
  // 503, no staff session — falls back to the legacy client mint so
  // creation never blocks. Existing invoices are never renumbered.
  // Cancelling the dialog after a successful allocation burns that
  // one sequence number (a gap, never a duplicate) — the safe side.
  var docNumber = existing?.number ?? newInvoiceNumber(b2b: isB2b);
  // Asked for in the background so the form opens at once; the answer
  // is waited for only when Save is pressed, by which time it is here.
  final allocating =
      existing == null ? nextInvoiceNumber(b2b: isB2b) : null;
  // The server did not issue the running number, so the invoice
  // carries the time-stamped one. Said on save, never silently.
  var offlineNumber = false;
  var savedId = existing?.id;
  final name =
      TextEditingController(text: existing?.customerName ?? prefillName);
  final agency =
      TextEditingController(text: existing?.agencyName ?? prefillAgency);
  final phone =
      TextEditingController(text: existing?.phone ?? prefillPhone);
  final email =
      TextEditingController(text: existing?.email ?? prefillEmail);
  final category = TextEditingController(
      text: existing?.serviceCategory ?? prefillCategory);
  final discount = TextEditingController(
      text: existing != null &&
              existing.isForeign &&
              existing.items.any((i) => i.unitFx > 0)
          ? '${existing.discountFx}'
          : '${existing?.discountPkr ?? prefillDiscountPkr ?? 0}');
  final discountPct =
      TextEditingController(text: '${existing?.discountPct ?? 0}');
  final margin =
      TextEditingController(text: '${existing?.marginPkr ?? 0}');
  final tax = TextEditingController(text: '${existing?.taxPkr ?? 0}');
  final paid = TextEditingController(text: '${existing?.paidPkr ?? 0}');
  final notes =
      TextEditingController(text: existing?.notes ?? prefillNotes);
  final terms = TextEditingController(text: existing?.terms);
  // Hotel, transport and flight of an Umrah invoice, for its voucher.
  final travel = travelDraft(existing?.travel ?? const {});
  var dept = existing?.dept ??
      prefillDept ??
      (me != null && me.department != Department.superAdmin
          ? me.department.id
          : 'umrah');
  // "Other" keeps the invoice where it was (or with its maker's desk).
  final otherDept = !kInvoiceCategories.containsKey(dept)
      ? dept
      : (me != null &&
              me.department != Department.superAdmin &&
              !kInvoiceCategories.containsKey(me.department.id)
          ? me.department.id
          : 'sales');
  // An invoice that came with its category keeps it.
  var categoryPicked = existing != null || prefillDept != null;
  final items = <(TextEditingController, TextEditingController,
      TextEditingController)>[];

  // The facts a service form gave for a line, kept while its wording
  // is as the form wrote it; a line reworded by hand prints as typed.
  final lineDetails = <TextEditingController, (String, List<ItemDetail>)>{};

  /// Vendor costs entered with a service line (the COST AND MARGIN
  /// box's vendor), keyed by the line's description box. They post
  /// as vendor bills when the invoice saves; a line removed before
  /// saving takes its cost with it. Empty vendor, nothing here.
  final lineCosts = <TextEditingController, ServiceCostLink>{};

  /// Travellers chosen from the register for this invoice: on save
  /// they post to the agent/customer account (status and link, no
  /// money), so the register never still says "Not posted" for a
  /// traveller this invoice used.
  final pickedTravellers = <ListedTraveller>[];

  // The imported traveller record a line bills. It stays with the line
  // when its description is edited; the record itself is never changed.
  final lineRows = <TextEditingController, String>{};

  // A line whose price was turned from rupees into the invoice's
  // currency keeps its rupee price, keyed by its price box: the text the
  // box was given, and how its printed facts read at a price. When the
  // rate in force changes the price is turned again from the rupees, so
  // every line follows the invoice's one rate. A price typed over by
  // hand is the desk's own and is left alone.
  final lineSource = <TextEditingController,
      (RupeeSource, String, List<ItemDetail> Function(num unit)?)>{};
  void addItem(
      {String? title,
      int? qty,
      num? unit,
      List<ItemDetail> details = const [],
      String rowId = '',
      RupeeSource? source,
      List<ItemDetail> Function(num unit)? detailsFor}) {
    final t = TextEditingController(text: title);
    if (rowId.isNotEmpty) lineRows[t] = rowId;
    // The note of where a price came from is never saved or printed.
    final shown = [
      for (final d in details)
        if (d.label != kRupeeSourceLabel) d,
    ];
    if (shown.isNotEmpty) lineDetails[t] = (title ?? '', shown);
    final price = TextEditingController(text: unit == null ? '' : '$unit');
    if (source != null && unit != null) {
      lineSource[price] = (source, price.text, detailsFor);
    }
    items.add((
      t,
      TextEditingController(text: '${qty ?? 1}'),
      price,
    ));
  }

  final prefillFx = existing == null &&
      prefillCurrency != 'PKR' &&
      prefillItems != null &&
      prefillItems.isNotEmpty &&
      prefillItems.every((i) => i.unitFx > 0);
  // Prices typed in SAR or USD on an invoice made in that currency.
  final fxLines = existing != null &&
      existing.isForeign &&
      existing.items.any((i) => i.unitFx > 0);
  if (existing != null && existing.items.isNotEmpty) {
    for (final i in existing.items) {
      addItem(
          title: i.title,
          qty: i.qty,
          unit: fxLines ? i.unitFx : i.unitPkr,
          details: i.details, rowId: i.rowId);
    }
  } else if (prefillItems != null && prefillItems.isNotEmpty && prefillFx) {
    // A booking sold in SAR or USD: its prices arrive as typed, and the
    // invoice is issued in that currency at the day's rate. The
    // booking's own rate of exchange is not printed on the lines: the
    // invoice is stamped with its own rate, printed once (audit D19).
    for (final i in prefillItems) {
      addItem(
          title: i.title,
          qty: i.qty,
          unit: i.unitFx,
          details: [
            for (final d in i.details)
              if (d.label != 'Rate of exchange' && d.label != 'ROE') d,
          ],
          rowId: i.rowId);
    }
  } else if (prefillItems != null && prefillItems.isNotEmpty) {
    // H3: full prefilled lines (quotation conversion) — amounts
    // included, unlike the name-only lead/booking prefills below.
    // A price of 0 arrives as "not typed yet" (traveller lines): the
    // box stays empty and the save below refuses it by name.
    for (final i in prefillItems) {
      addItem(
          title: i.title,
          qty: i.qty,
          unit: i.unitPkr == 0 ? null : i.unitPkr,
          details: i.details, rowId: i.rowId);
    }
  } else {
    addItem(title: prefillItem);
  }
  // Lines added to an EXISTING invoice (travellers billed by name).
  // Nothing is saved until the operator presses Save invoice.
  for (final i in appendItems ?? const <InvoiceItem>[]) {
    addItem(title: i.title, qty: i.qty, unit: i.unitPkr == 0 ? null : i.unitPkr);
  }


  // Double-submit guard: "Save invoice" awaits a network write, and a
  // second (or third) tap while it runs minted a NEW invoice number
  // each time — three real invoices and three CEO WhatsApp pings from
  // one impatient finger, observed live on 13 Aug. One flag, set
  // before the first await, ends the class.
  var saving = false;
  // A press never got its answer: the invoice may be saved.
  var unanswered = false;
  // An invoice issued in SAR or USD: prices are typed in that currency
  // and kept in rupees at the day's rate, fixed when it is saved. One
  // made from a quotation keeps its rupee lines and its own rate.
  // The invoice's own date: the sale is posted to the ledger on it.
  var invoiceDate = existing?.createdAt ?? DateTime.now();
  var currency = prefillFx
      ? prefillCurrency
      : existing == null || fxLines
          ? existing?.currency ?? 'PKR'
          : 'PKR';
  StateSetter? repaint;
  FxStamp? fxStamp = fxLines
      ? FxStamp(
          currency: existing.currency,
          rate: existing.fxRate,
          source: existing.rateSource)
      : null;
  var fxLoading = false;
  // Why the rate could not be read (no network, a refusal), kept apart
  // from "there is no Daily ROE": the two need different words.
  String? fxFailed;
  // The server asked why a typed rate is used: the reason box shows.
  var serverWantsReason = false;
  final fxRateBox = TextEditingController();
  final fxReason = TextEditingController();
  bool foreign() => currency != 'PKR';

  /// A line has a price typed in the invoice's currency.
  bool pricedRows() =>
      items.any((r) => (parseMoneyInput(r.$3.text).value ?? 0) > 0);

  /// A rate as people write it: 77, 75.5 (never 77.0).
  String rateWords(double r) {
    final t = r.toStringAsFixed(6).replaceFirst(RegExp(r'0+$'), '');
    return t.endsWith('.') ? t.substring(0, t.length - 1) : t;
  }

  // The currencies an invoice may be issued in: PKR and the ones
  // switched on in Daily ROE (the server's own three until the list
  // has been read). AED is offered only when it is switched on.
  var currencyChoices = <String>['PKR', 'SAR', 'USD'];
  unawaited(container.read(fxCurrenciesProvider.future).then((list) {
    currencyChoices = [
      'PKR',
      for (final c in list)
        if (c.active && c.code != 'PKR') c.code,
    ];
    repaint?.call(() {});
  }).catchError((_) {}));

  /// The invoice's own day in Pakistan: the rate is asked, shown and
  /// stamped for it, and the ledger checks it against the same day.
  String invoiceDay() => pkDayOf(invoiceDate);

  /// "today's Daily ROE", or "the Daily ROE for 15 Dec" on a back-dated
  /// invoice.
  String dailyWords() {
    if (invoiceDay() == pkDayOf(DateTime.now())) return "today's Daily ROE";
    final d = DateTime.parse(invoiceDay());
    final sameYear = d.year == DateTime.now().year;
    return 'the Daily ROE for ${DateFormat(sameYear ? 'd MMM' : 'd MMM y').format(d)}';
  }

  /// "today", or "15 Dec" on a back-dated invoice.
  String dayWords() {
    final w = dailyWords();
    return w.startsWith('today') ? 'today' : w.substring('the Daily ROE for '.length);
  }

  /// The rate typed on this invoice, 0 when none or not a rate.
  double typedRate() => parseRateInput(fxRateBox.text).value ?? 0;

  /// Why the rate typed cannot be used, or null.
  String? rateError() => parseRateInput(fxRateBox.text).error;

  /// Whether this login may type its own rate (the server decides; a
  /// rate it has not answered yet is offered and checked on save).
  bool mayTypeRate() => fxStamp == null || fxStamp!.canOverride;

  /// A typed rate that is not the Daily ROE needs a reason on record.
  bool rateDiffers() {
    final t = typedRate();
    if (t <= 0) return false;
    final day = fxStamp == null || fxStamp!.missing ? 0.0 : fxStamp!.value;
    return day <= 0 || (t - day).abs() > 0.0000005;
  }

  /// Whether a reason must be given: a rate typed that is not the Daily
  /// ROE, or one the server asked about. A box cleared to use the Daily
  /// ROE needs none, whatever the server said of the rate it held
  /// (review RV-INV-3).
  bool reasonNeeded() =>
      rateDiffers() ||
      (serverWantsReason && fxRateBox.text.trim().isNotEmpty);

  /// The rate in force: the one typed (0 while it cannot be read), else
  /// the Daily ROE of the invoice's day.
  double fxRateNow() {
    if (fxRateBox.text.trim().isNotEmpty) return typedRate();
    return fxStamp == null || fxStamp!.missing ? 0 : fxStamp!.value;
  }

  /// Turns every line priced from rupees again at [rate] (the rate in
  /// force when none is given), so no line keeps an older rate.
  void reprice([double? rate]) {
    final r = rate ?? fxRateNow();
    if (!foreign() || fxLines || r <= 0) return;
    for (final row in items) {
      final src = lineSource[row.$3];
      if (src == null) continue;
      if (row.$3.text != src.$2) {
        // Typed over by hand: the desk's own price from now on.
        lineSource.remove(row.$3);
        continue;
      }
      final unit = priceFromRupees(src.$1, r);
      final text = '$unit';
      row.$3.text = text;
      lineSource[row.$3] = (src.$1, text, src.$3);
      final kept = lineDetails[row.$1];
      if (src.$3 != null && kept != null) {
        lineDetails[row.$1] = (kept.$1, src.$3!(unit));
      }
    }
  }

  /// Asks the server for the rate of the invoice's own day.
  Future<void> fetchRate() async {
    if (!foreign() || fxLines) return;
    final c = currency;
    final day = invoiceDay();
    fxStamp = null;
    fxFailed = null;
    fxLoading = true;
    repaint?.call(() {});
    FxStamp? got;
    String? failed;
    try {
      got = await container.read(fxApiProvider).rate(c, date: day);
    } on FxFailure catch (e) {
      failed = e.message;
    } catch (_) {
      failed = 'Could not reach the server.';
    }
    // A newer question (another currency or day) answers instead.
    if (currency != c || invoiceDay() != day) return;
    fxStamp = got;
    fxFailed = failed;
    fxLoading = false;
    reprice();
    repaint?.call(() {});
  }

  if (prefillFx) unawaited(fetchRate());

  /// The words under the currency about the rate, and whether they warn.
  (String, bool) fxNote() {
    final addIt = fxStamp?.canManage ?? false
        ? 'add it in Daily ROE Management'
        : 'ask the accounts manager or the CEO to add it in Daily ROE '
            'Management';
    if (fxLoading) {
      return (
        dayWords() == 'today'
            ? 'Getting today\'s rate…'
            : 'Getting the rate for ${dayWords()}…',
        false
      );
    }
    if (fxLines) {
      return (
        'Prices are in $currency. The rate on this invoice stays '
            '1 $currency = PKR ${fxStamp!.rate}.',
        false
      );
    }
    if (rateError() != null) {
      return (
        'The rate typed above cannot be used. Correct it, or clear the box '
            'to use ${dailyWords()}.',
        true
      );
    }
    if (typedRate() > 0) {
      return (
        'Prices are in $currency. Every line on this invoice is turned into '
            'rupees at 1 $currency = PKR ${rateWords(typedRate())}, the rate '
            'typed above.',
        false
      );
    }
    if (fxStamp == null && fxFailed != null) {
      final why = fxFailed!.replaceAll(RegExp(r'[.\s]+$'), '');
      return (
        'The $currency rate for ${dayWords()} could not be read ($why). '
            'Press Try again.',
        true
      );
    }
    if (fxStamp == null || fxStamp!.missing) {
      return (
        mayTypeRate()
            ? 'There is no $currency Daily ROE for ${dayWords()}. Type the '
                'rate above for this invoice, or $addIt.'
            : 'There is no $currency Daily ROE for ${dayWords()}. Ask the '
                'accounts manager or the CEO to add it in Daily ROE '
                'Management.',
        true
      );
    }
    return (
      'Prices are in $currency. 1 $currency = PKR ${fxStamp!.rate} '
          '(${dailyWords()}), fixed on this invoice when it is saved.'
          '${mayTypeRate() ? ' Type a rate above to use your own.' : ''}',
      false
    );
  }

  /// The rupees of the [k]th line of a SAR invoice at [rate]: qty × price
  /// × rate, rounded once, which is what the line posts (the shown and
  /// the posted figure are one). A line of a saved SAR invoice left as it
  /// was keeps the rupees it was saved and posted at.
  ({num line, num unit}) pkrOfLine(int k, int qty, num unitFx, num rate) {
    final saved = fxLines ? existing.items : const <InvoiceItem>[];
    final old = k < saved.length ? saved[k] : null;
    if (old != null &&
        old.qty == qty &&
        old.unitFx == unitFx &&
        rate == (existing?.fxRateValue ?? 0)) {
      return (line: old.totalPkr, unit: old.unitPkr);
    }
    final line = fxLinePkr(unitFx, qty, rate);
    // Kept to more than two places, so that qty × unit is the line.
    return (line: line, unit: qty > 0 ? line / qty : 0);
  }

  // One line for each traveller; a name already on the invoice is
  // left out and said, so nobody is billed twice.
  Future<void> addTravellers(BuildContext context, StateSetter setLocal,
      List<({String name, String passport, ListedTraveller? register})>
          people) async {
    final messenger = ScaffoldMessenger.of(context);
    final ask = await askTravellerLineRate(context,
        count: people.length,
        service: serviceCategoryLabel(dept),
        currency: currency);
    if (ask == null) return;
    var skipped = 0;
    setLocal(() {
      if (items.length == 1 &&
          items.first.$1.text.trim().isEmpty &&
          items.first.$3.text.trim().isEmpty) {
        items.clear();
      }
      for (final t in people) {
        if (travellerAlreadyBilled(
            [for (final r in items) r.$1.text], t.name, t.passport)) {
          skipped++;
          continue;
        }
        final r = t.register;
        if (r != null) pickedTravellers.add(r);
        addItem(
            title: travellerLineTitle(ask.service, t.name, t.passport),
            unit: ask.ratePkr == 0 ? null : ask.ratePkr,
            details: [
              ItemDetail('Traveller', t.name),
              if (t.passport.isNotEmpty)
                ItemDetail('Passport no.', t.passport),
              if ((r?.gender ?? '').isNotEmpty)
                ItemDetail('Gender', r!.gender),
              if ((r?.dateOfBirth ?? '').isNotEmpty)
                ItemDetail('Date of birth', r!.dateOfBirth),
              if ((r?.nationality ?? '').isNotEmpty)
                ItemDetail('Nationality', r!.nationality),
              if ((r?.passportExpiry ?? '').isNotEmpty)
                ItemDetail('Passport expiry', r!.passportExpiry),
            ]);
      }
      if (items.isEmpty) addItem();
    });
    final added = people.length - skipped;
    messenger.showSnackBar(SnackBar(
        content: Text('$added traveller${added == 1 ? '' : 's'} added'
            '${skipped > 0 ? ', $skipped already on this invoice' : ''}.')));
  }

  // Imported travellers no invoice holds yet: each becomes a line that
  // carries its record, so saving links the same record to this invoice.
  Future<void> addImported(BuildContext context, StateSetter setLocal) async {
    final messenger = ScaffoldMessenger.of(context);
    final on = {
      for (final r in items)
        if ((lineRows[r.$1] ?? '').isNotEmpty) lineRows[r.$1]!,
    };
    final List<ImportedTraveller>? picked = await showImportedTravellerPicker(
        context,
        service: kServiceOfInvoiceDept[dept] ?? '',
        account: agency.text.trim().isNotEmpty
            ? agency.text.trim()
            : name.text.trim(),
        alreadyOn: on);
    if (picked == null || picked.isEmpty || !context.mounted) return;
    // An imported traveller's rate is in rupees: on a SAR invoice it is
    // turned at the invoice's rate (or left to type when it has none).
    num inCurrency(num pkr) => !foreign()
        ? pkr
        : fxRateNow() > 0
            ? money2(pkr / fxRateNow())
            : 0;
    final rates = {for (final t in picked) inCurrency(t.salePkr)};
    final ask = await askTravellerLineRate(context,
        count: picked.length,
        service: serviceCategoryLabel(dept),
        currency: currency,
        ratePkr: rates.length == 1 ? rates.single : 0);
    if (ask == null) return;
    var added = 0;
    setLocal(() {
      if (items.length == 1 &&
          items.first.$1.text.trim().isEmpty &&
          items.first.$3.text.trim().isEmpty) {
        items.clear();
      }
      for (final t in picked) {
        if (on.contains(t.id)) continue;
        final rate = ask.ratePkr > 0 ? ask.ratePkr : inCurrency(t.salePkr);
        // The rupee rate turned at the invoice's rate keeps its rupees,
        // so the line follows the rate if it changes.
        final turned = foreign() &&
            t.salePkr > 0 &&
            rate != 0 &&
            rate == inCurrency(t.salePkr);
        addItem(
            title: travellerLineTitle(ask.service, t.name, t.passport),
            unit: rate == 0 ? null : rate,
            rowId: t.id,
            source: turned ? (pkr: t.salePkr, fx: 0) : null,
            details: [
              ItemDetail('Traveller', t.name),
              if (t.passport.isNotEmpty) ItemDetail('Passport', t.passport),
              for (final d in t.details)
                if (!{'Passenger name', 'Guest name', 'Passport number'}
                    .contains(d.label))
                  ItemDetail(d.label, d.value),
            ]);
        added++;
      }
      if (items.isEmpty) addItem();
    });
    messenger.showSnackBar(SnackBar(
        content: Text('$added imported traveller${added == 1 ? '' : 's'} '
            'added. They are linked to this invoice when it is saved.')));
  }

  // A line priced from Service Rate Management: the rate times its
  // quantities (2 rooms × 6 nights), in the invoice's currency.
  Future<void> addFromRates(BuildContext context, StateSetter setLocal) async {
    final messenger = ScaffoldMessenger.of(context);
    final r = await showServiceRatePicker(context,
        kind: kRateKindOfInvoiceDept[dept] ?? 'other', b2b: isB2b);
    if (r == null || !context.mounted) return;
    final counts = await askRateQuantities(context, r);
    if (counts == null) return;
    num unit = r.rate;
    var roe = '';
    RupeeSource? source;
    final basis = r.basis;
    // The facts of the line at a price in the invoice's currency: the
    // rate, and for a hotel its rooms, nights, guests and basis.
    final hotel = r.tab == 'hotel';
    List<ItemDetail> rateFacts(num price, String cur) => serviceRateFacts(
        basis: basis,
        counts: counts,
        price: price,
        currency: cur,
        hotel: hotel);
    if (r.currency != currency && currency != 'PKR') {
      // A rupee rate on a SAR invoice turns at the invoice's own rate.
      final inv = fxRateNow();
      if (r.currency != 'PKR' || inv <= 0) {
        messenger.showSnackBar(failureBar(r.currency != 'PKR'
            ? 'This rate is in ${r.currency} and the invoice is in '
                '$currency. Change the invoice currency, or type the '
                'price.'
            : 'This rate is in PKR. Set the invoice\'s rate of '
                'exchange first, or type the $currency price.'));
        return;
      }
      // The rupee rate is kept, and the line says its price in
      // $currency: no rate of its own is printed, since the invoice
      // prints its one rate (audit MONEY-4).
      source = (pkr: r.rate, fx: 0);
      unit = priceFromRupees(source, inv);
    } else if (r.currency != currency) {
      var mayAdd = false;
      try {
        final day = await container.read(fxApiProvider).rate(r.currency);
        roe = day.missing ? '' : day.rate;
        mayAdd = day.canManage;
      } catch (_) {}
      final rate = num.tryParse(roe) ?? 0;
      if (rate <= 0) {
        messenger.showSnackBar(failureBar(
            'There is no ${r.currency} rate for today. '
            '${mayAdd ? 'Add it' : 'Ask the accounts manager or the CEO to '
                'add it'} in Daily ROE Management first.'));
        return;
      }
      unit = money2(r.rate * rate);
    }
    final qty = priceQuantity(basis, counts) ?? 1;
    setLocal(() {
      if (items.length == 1 &&
          items.first.$1.text.trim().isEmpty &&
          items.first.$3.text.trim().isEmpty) {
        items.clear();
      }
      if (source != null) {
        addItem(
            title: r.title,
            qty: qty,
            unit: unit,
            details: rateFacts(unit, currency),
            source: source,
            detailsFor: (u) => rateFacts(u, currency));
        return;
      }
      // A foreign rate on a rupee invoice: the line's own rate is the
      // only one there is, so the ROE goes on the line too.
      addItem(
          title: r.title,
          qty: qty,
          unit: unit,
          details: serviceRateFacts(
              basis: basis,
              counts: counts,
              price: r.rate,
              currency: r.currency,
              hotel: hotel,
              roe: roe));
    });
  }

  // Save refusals render at the top of the form and the form scrolls
  // to them. A refusal the operator cannot see is a Save button that
  // "does nothing" — the old silent `return` on an empty name or an
  // unparseable amount was exactly that.
  String? formError;
  final formScroll = ScrollController();
  void showFormError(String message) {
    formError = message;
    if (formScroll.hasClients) {
      formScroll.animateTo(0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut);
    }
  }

  // What the account of this invoice holds already, said where an advance is
  // typed: the same money typed there is posted a second time.
  Widget moneyOnAccount() => Consumer(builder: (context, ref, _) {
        final ledger = ref.watch(finTxnsProvider).value;
        final parties = ref.watch(partiesProvider).value;
        if (ledger == null || parties == null) return const SizedBox.shrink();
        return ListenableBuilder(
            listenable: Listenable.merge([name, phone]),
            builder: (context, _) {
              final asTyped = InvoiceDoc(
                  number: '',
                  partyType: isB2b ? 'b2b' : 'b2c',
                  agentId: isB2b ? agentId : '',
                  customerName: name.text,
                  phone: phone.text,
                  dept: dept,
                  items: const []);
              // The account the sale stands on, while the form says the same.
              final sale = existing != null &&
                      receiptAccountKey(existing) == receiptAccountKey(asTyped)
                  ? saleEntryOf(existing, ledger)
                  : null;
              final party = sale == null
                  ? receiptAccountOf(asTyped, parties)
                  : parties.where((p) => p.id == sale.partyId).firstOrNull;
              final held = party == null ? 0 : excessTotalPkr(party, ledger);
              if (held <= 0) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    '${rs(held)} is on this account. Use Excess Amount. An '
                    'amount typed here is posted as new money.',
                    key: const ValueKey('invoice-on-account'),
                    style: AppType.bodySmall(color: cc.warning)),
              );
            });
      });

  // Live totals (audit M-5): the same arithmetic InvoiceDoc applies
  // at save, shown while typing — a wrong line or discount is
  // visible BEFORE it posts, not discovered in the ledger after.
  // Display only; the save still blocks on any amount that cannot
  // be read. Layout restructure (§2.4): rendered as a sticky footer
  // below the form scroll (above the dialog actions) instead of at
  // the scroll's bottom, so Total moves in view while the first
  // line is being typed. Same computation, new position.
  Widget liveTotalsBar() => Builder(builder: (context) {
        num liveMoney(TextEditingController c) =>
            parseMoneyInput(c.text).value ?? 0;
        // The same quantity the save uses: a quantity it would refuse
        // counts nothing here (INV-7).
        // A price without words counts here too: Save asks what it is for.
        final liveSubtotal = items.fold<num>(0, (s, row) {
          final qty = invoiceQty(row.$2.text).qty ?? 0;
          return s + qty * liveMoney(row.$3);
        });
        // In rupees, line by line as the save posts them (qty × price ×
        // rate, rounded once), less the discount at the rate.
        num livePkr(double rate) {
          var k = 0;
          num sum = 0;
          for (final row in items) {
            final price = liveMoney(row.$3);
            if (row.$1.text.trim().isEmpty && price <= 0) continue;
            final qty = invoiceQty(row.$2.text).qty ?? 0;
            sum += pkrOfLine(k++, qty, price, rate).line;
          }
          return money2(sum - money2(liveMoney(discount) * rate));
        }
        final livePct = parseDecimalInput(discountPct.text).value ?? 0;
        final liveDiscount =
            money2((liveSubtotal * livePct / 100).round() + liveMoney(discount));
        final liveTotal = liveSubtotal -
            liveDiscount +
            liveMoney(margin) +
            liveMoney(tax);
        final livePaid = liveMoney(paid);
        Widget line(String label, num v, {bool bold = false}) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(children: [
                Expanded(
                    child: Text(label,
                        style: bold
                            ? AppType.h3().copyWith(fontSize: 14)
                            : AppType.bodySmall())),
                Text(
                    foreign()
                        ? '$currency ${MoneyFormat().format(v)}'
                        : formatPkr(v),
                    style: bold
                        ? AppType.h3().copyWith(fontSize: 14)
                        : AppType.bodySmall()),
              ]),
            );
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm, vertical: 8),
          decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line),
          ),
          child: Column(children: [
            line('Subtotal', liveSubtotal),
            if (liveDiscount > 0) line('Discount', -liveDiscount),
            if (liveMoney(margin) > 0)
              line('Service charges', liveMoney(margin)),
            if (liveMoney(tax) > 0) line('Tax / fees', liveMoney(tax)),
            const Divider(height: 10),
            line('Total', liveTotal, bold: true),
            if (foreign() && fxRateNow() > 0)
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                    '${formatPkr(livePkr(fxRateNow()))} at '
                    '1 $currency = PKR ${rateWords(fxRateNow())}',
                    key: const ValueKey('invoice-fx-pkr'),
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ),
            if (livePaid > 0 && !foreign()) ...[
              line('Paid (advance)', livePaid),
              line('Balance', liveTotal - livePaid),
            ],
            // A SAR invoice's money in is kept in rupees at the rate it
            // was received at: shown in rupees, never as SAR.
            if (livePaid > 0 && foreign())
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                    'Received so far ${formatPkr(livePaid)}'
                    '${fxRateNow() > 0 ? '  ·  balance about '
                        '${formatPkr(money2(livePkr(fxRateNow()) - livePaid))}' : ''}',
                    key: const ValueKey('invoice-fx-received'),
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ),
          ]),
        );
      });

  /// What is written in the boxes and chosen beside them. Closing a form that
  /// is as it opened loses nothing.
  String written() => [
        for (final c in [
          name, agency, phone, email, category, discount, discountPct, //
          margin, tax, paid, notes, terms, fxRateBox, fxReason,
        ])
          c.text,
        for (final (title, qty, price) in items) ...[
          title.text,
          qty.text,
          price.text,
        ],
        agentId,
        dept,
        currency,
        '$invoiceDate',
        dealtBy,
        // Typed in boxes of its own; a row left empty is nothing.
        json.encode(cleanTravel(travel)),
      ].join('\n');
  final asOpened = written();

  // Ctrl+Enter presses Save from anywhere in the editor.
  VoidCallback? saveNow;
  // What was posted, once the editor has closed.
  PostedEntry? card;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) {
        repaint = setLocal;
        return TypedWindow(
        typed: () => written() != asOpened,
        busy: saving,
        what: 'invoice',
        saves: true,
        unanswered: unanswered,
        look: 'in Invoices & Receipts',
        child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter, control: true):
              () => saveNow?.call(),
          const SingleActivator(LogicalKeyboardKey.enter, meta: true): () =>
              saveNow?.call(),
        },
        child: Focus(
        autofocus: true,
        child: AlertDialog(
        clipBehavior: Clip.antiAlias,
        backgroundColor: cc.paper,
        insetPadding: phoneEditor(context)
            ? const EdgeInsets.symmetric(horizontal: 8, vertical: 12)
            : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        titlePadding: EdgeInsets.zero,
        contentPadding: EdgeInsets.fromLTRB(
            phoneEditor(context) ? 12 : 20, 16,
            phoneEditor(context) ? 12 : 20, 4),
        title: InvoiceEditorHeader(
          title: existing == null
              ? 'New ${isB2b ? 'B2B' : 'B2C'} Invoice'
              : 'Edit ${existing.number}',
          sub: bookingNumber.isNotEmpty
              ? 'From booking $bookingNumber'
              : existing == null
                  ? 'The number is given when you save'
                  : existing.customerName,
          pill: isB2b ? 'B2B · TRAVEL AGENT' : 'B2C · CUSTOMER',
          onClose: saving ? null : () => Navigator.maybePop(context),
        ),
        content: SizedBox(
          width: phoneEditor(context)
              ? MediaQuery.sizeOf(context).width
              : dialogWidth(context, 820),
          // Layout restructure (§2.4): the form scrolls in a bounded
          // box and the live totals sit in a sticky footer below it
          // (above the framework-pinned actions), always in view.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Flexible: with the keyboard up a phone has 350px for
              // the whole dialog, and a fixed share of the screen
              // pushed the totals under the Save button.
              Flexible(
                  child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height *
                        (phoneEditor(context) ? 0.56 : 0.58)),
                child: SingleChildScrollView(
                  controller: formScroll,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                if (formError != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: AppSpace.md),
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
                        child: Text(formError!,
                            style: AppType.bodySmall(color: cc.error)
                                .copyWith(fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                InvoiceEditorSection(no: '1', title: 'Bill to', children: [
                if (existing == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.md),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SegmentedButton<bool>(
                        key: const ValueKey('invoice-party-type'),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                              value: false,
                              label: Text('B2C — Direct customer')),
                          ButtonSegment(
                              value: true, label: Text('B2B — Travel agent')),
                        ],
                        selected: {isB2b},
                        onSelectionChanged: (v) => setLocal(() {
                          isB2b = v.first;
                          // The agent's own words never go to a direct
                          // customer.
                          if (!isB2b && agentId.isNotEmpty) {
                            for (final c in [name, agency, phone, email]) {
                              c.clear();
                            }
                            agentId = '';
                          }
                        }),
                      ),
                    ),
                  ),
                if (isB2b)
                  // Type to find the agent; choosing one fills the
                  // name, phone and email.
                  FutureBuilder<List<QuotationAgent>>(
                    future: agentsFuture ??= fetchQuotationAgents(),
                    builder: (context, snap) {
                      final agents = snap.data ?? const <QuotationAgent>[];
                      if (snap.hasError) {
                        return Padding(
                          padding:
                              const EdgeInsets.only(bottom: AppSpace.md),
                          child: Text(
                              'The agent list could not be loaded. Type '
                              'the agent below.',
                              style:
                                  AppType.bodySmall(color: cc.textSecondary)),
                        );
                      }
                      // A new account opened from here is chosen at once.
                      void choose(QuotationAgent a) {
                        // The agency line follows the agent. Words the
                        // clerk typed there himself stay.
                        final before = agents
                            .where((x) => x.id == agentId)
                            .firstOrNull;
                        if ({
                          '',
                          agentLinkedName,
                          before?.name,
                          before?.company,
                        }.contains(agency.text.trim())) {
                          agency.text = a.company.isEmpty ? a.name : a.company;
                        }
                        agentId = a.id;
                        agentLinkedName = a.name;
                        name.text = a.name;
                        if (a.salesAgent.isNotEmpty) dealtBy = a.salesAgent;
                        phone.text = a.phone;
                        email.text = a.email;
                      }

                      void made(QuotationAgent a) => setLocal(() {
                            agentsFuture = Future.value([...agents, a]);
                            choose(a);
                          });
                      if (snap.connectionState == ConnectionState.done &&
                          agents.isEmpty) {
                        return Padding(
                          padding:
                              const EdgeInsets.only(bottom: AppSpace.md),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('No travel agent is saved yet.',
                                    key: const ValueKey('invoice-agent-none'),
                                    style: AppType.bodySmall(
                                        color: cc.textSecondary)),
                                NewAgentButton(typed: '', onMade: made),
                              ]),
                        );
                      }
                      if (agents.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppSpace.md),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                        SearchPickerField(
                          key: const ValueKey('invoice-agent-search'),
                          label: 'Registered travel agent',
                          hint: 'Choose a travel agent',
                          icon: Icons.business_outlined,
                          value: agentId,
                          options: [
                            for (final a in agents)
                              PickOption(a.id, a.name,
                                  subtitle: [
                                    if (a.code.isNotEmpty) a.code,
                                    if (a.phone.isNotEmpty) a.phone,
                                    if (a.city.isNotEmpty) a.city,
                                  ].join(' · '),
                                  tag: 'Travel agent',
                                  search: '${a.company} ${a.email}'),
                          ],
                          onChanged: (id) {
                            final a = agents
                                .where((x) => x.id == id)
                                .firstOrNull;
                            if (a == null) return;
                            setLocal(() => choose(a));
                          },
                        ),
                        if (agentId.isEmpty)
                          NewAgentButton(typed: '', onMade: made),
                        if (agentId.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: InputChip(
                              key: const ValueKey('invoice-agent-linked'),
                              avatar: Icon(Icons.link,
                                  size: 16, color: cc.success),
                              label: Text('Posts to the ledger of '
                                  '$agentLinkedName'),
                              deleteButtonTooltipMessage:
                                  'Unlink this agent',
                              onDeleted: () =>
                                  setLocal(() => agentId = ''),
                            ),
                          ),
                        ]),
                      );
                    },
                  ),
                if (!isB2b)
                  // A saved customer fills the name, phone and email; a
                  // new one is opened from the popup.
                  FutureBuilder<List<QuotationAgent>>(
                    future: customersFuture ??= fetchQuickCustomers(),
                    builder: (context, snap) {
                      final saved = snap.data ?? const <QuotationAgent>[];
                      void pick(QuotationAgent a) => setLocal(() {
                            name.text = a.name;
                            phone.text = a.phone;
                            email.text = a.email;
                          });
                      return Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppSpace.md),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (saved.isNotEmpty)
                                SearchPickerField(
                                  key: const ValueKey(
                                      'invoice-customer-search'),
                                  label: 'Saved customer',
                                  hint: 'Choose a saved customer',
                                  value: '',
                                  options: [
                                    for (final a in saved)
                                      PickOption(a.id, a.name,
                                          subtitle: [
                                            if (a.code.isNotEmpty) a.code,
                                            if (a.phone.isNotEmpty) a.phone,
                                          ].join(' · '),
                                          tag: 'Customer',
                                          search: a.email),
                                  ],
                                  onChanged: (id) {
                                    final a = saved
                                        .where((x) => x.id == id)
                                        .firstOrNull;
                                    if (a != null) pick(a);
                                  },
                                ),
                              if (!snap.hasError)
                                NewAgentButton(
                                    customer: true,
                                    typed: '',
                                    onMade: (a) {
                                      customersFuture =
                                          Future.value([...saved, a]);
                                      pick(a);
                                    }),
                            ]),
                      );
                    },
                  ),
                // Sectioned form (premium pass): the editor was one
                // bare stack; eyebrows name each block so the eye
                // lands on Customer / Line items / Charges without
                // reading every label. Display only.
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(isB2b ? 'AGENT' : 'CUSTOMER',
                      style:
                          AppType.eyebrow(color: cc.textTertiary)),
                ),
                const SizedBox(height: AppSpace.sm),
                AdaptiveRow(spacing: AppSpace.smd, children: [
                  Expanded(
                    child: TextField(
                        controller: name,
                        decoration: InputDecoration(
                            labelText: isB2b
                                ? 'Agent name *'
                                : 'Customer name *')),
                  ),
                  Expanded(
                    child: isB2b
                        ? TextField(
                            controller: agency,
                            decoration: const InputDecoration(
                                labelText: 'Agency name'))
                        : TextField(
                            controller: phone,
                            decoration: const InputDecoration(
                                labelText: 'Phone / WhatsApp')),
                  ),
                ]),
                const SizedBox(height: AppSpace.md),
                AdaptiveRow(spacing: AppSpace.smd, children: [
                  if (isB2b)
                    Expanded(
                      child: TextField(
                          controller: phone,
                          decoration: const InputDecoration(
                              labelText: 'Agent phone')),
                    ),
                  Expanded(
                    child: TextField(
                        controller: email,
                        decoration: InputDecoration(
                            labelText:
                                isB2b ? 'Agent email' : 'Email')),
                  ),
                ]),
                const SizedBox(height: AppSpace.md),
                Consumer(builder: (context, ref, _) {
                  // Watched here, so the names fill in as soon as the
                  // staff list arrives.
                  final team = [
                    for (final m in ref.watch(staffListProvider).value ??
                        const <StaffMember>[])
                      if (m.enabled &&
                          m.department != Department.superAdmin)
                        m,
                  ];
                  return DropdownButtonFormField<String>(
                  key: ValueKey('invoice-dealt-by-$dealtBy-${team.length}'),
                  initialValue: dealtBy,
                  isExpanded: true,
                  decoration: InputDecoration(
                      labelText: 'Dealt by (sales agent)',
                      helperText: mayChooseDealer
                          ? 'This invoice counts for this person in Sales '
                              'performance.'
                          : 'Filed under your own login.'),
                  items: [
                    for (final m in team)
                      if (mayChooseDealer || m.email == dealtBy)
                        DropdownMenuItem(
                            value: m.email,
                            child: Text(m.name.isEmpty ? m.email : m.name)),
                    if (!team.any((m) => m.email == dealtBy))
                      DropdownMenuItem(value: dealtBy, child: Text(dealtBy)),
                  ],
                  onChanged: mayChooseDealer
                      ? (v) => setLocal(() => dealtBy = v ?? dealtBy)
                      : null,
                );
                }),
                ]),
                InvoiceEditorSection(no: '2', title: 'Service', children: [
                AdaptiveRow(spacing: AppSpace.smd, children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      // Rebuilt when a service form sets the category.
                      key: ValueKey('invoice-category-$dept'),
                      initialValue: dept,
                      decoration:
                          const InputDecoration(labelText: 'Category'),
                      items: [
                        for (final c in kInvoiceCategories.entries)
                          DropdownMenuItem(
                              value: c.key, child: Text(c.value)),
                        DropdownMenuItem(
                            value: otherDept, child: const Text('Other')),
                      ],
                      onChanged: (v) => setLocal(() {
                        dept = v ?? dept;
                        categoryPicked = true;
                      }),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                        controller: category,
                        decoration: const InputDecoration(
                            labelText: 'Service details',
                            hintText: 'Umrah package, Dubai visa…')),
                  ),
                ]),
                ]),
                InvoiceEditorSection(
                    no: '3',
                    title: 'Services and travellers',
                    hint: 'Add a service with its ready form, or one '
                        'line for each traveller.',
                    children: [
                if (existing == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.smd),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: EntryDateButton(
                        key: const ValueKey('invoice-date'),
                        label: 'Invoice date',
                        value: invoiceDate,
                        onPicked: (d) {
                          setLocal(() => invoiceDate = d);
                          // The rate is the invoice day's: asked again.
                          unawaited(fetchRate());
                        },
                      ),
                    ),
                  ),
                if (existing == null || fxLines) ...[
                  AdaptiveRow(spacing: AppSpace.smd, children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: const ValueKey('invoice-currency'),
                        initialValue: currency,
                        decoration: const InputDecoration(
                            labelText: 'Invoice currency', isDense: true),
                        items: [
                          for (final c in currencyChoices)
                            DropdownMenuItem(value: c, child: Text(c)),
                          if (!currencyChoices.contains(currency))
                            DropdownMenuItem(
                                value: currency, child: Text(currency)),
                        ],
                        // Prices already typed are in this currency: it
                        // is locked once a line has a price.
                        onChanged: fxLines || pricedRows()
                            ? null
                            : (v) {
                                final c = v ?? 'PKR';
                                setLocal(() {
                                  currency = c;
                                  fxStamp = null;
                                  fxFailed = null;
                                  serverWantsReason = false;
                                  fxRateBox.clear();
                                  fxLoading = false;
                                });
                                unawaited(fetchRate());
                              },
                      ),
                    ),
                    // The rate of exchange is set once, here, for the whole
                    // invoice: every line is typed in $currency and turned
                    // into rupees at it. Left empty, the Daily ROE set by
                    // the accounts manager or the CEO is used.
                    if (foreign() && !fxLines)
                      Expanded(
                        child: TextField(
                            key: const ValueKey('invoice-fx-rate'),
                            controller: fxRateBox,
                            enabled: !fxLoading && mayTypeRate(),
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            // Lines priced from rupees follow the rate.
                            onChanged: (_) => setLocal(reprice),
                            decoration: InputDecoration(
                                labelText: 'Rate of exchange: PKR for 1 $currency',
                                hintText: fxStamp != null && !fxStamp!.missing
                                    ? '${fxStamp!.rate} (Daily ROE)'
                                    : 'e.g. 75.50',
                                errorText: rateError(),
                                errorMaxLines: 3,
                                isDense: true)),
                      ),
                    if (foreign() && !fxLines && reasonNeeded())
                      Expanded(
                        child: TextField(
                            key: const ValueKey('invoice-fx-reason'),
                            controller: fxReason,
                            onChanged: (_) => setLocal(() {}),
                            decoration: const InputDecoration(
                                labelText: 'Why this rate (kept on record)',
                                hintText: 'e.g. agreed with the agent',
                                isDense: true)),
                      ),
                  ]),
                  if (foreign())
                    Padding(
                      padding: const EdgeInsets.only(
                          top: 6, bottom: AppSpace.sm),
                      child: Row(children: [
                        Expanded(
                          child: Text(fxNote().$1,
                              key: const ValueKey('invoice-fx-note'),
                              style: AppType.bodySmall(
                                  color: fxNote().$2
                                      ? cc.error
                                      : cc.textSecondary)),
                        ),
                        if (!fxLines &&
                            !fxLoading &&
                            fxStamp == null &&
                            fxFailed != null)
                          TextButton(
                            key: const ValueKey('invoice-fx-retry'),
                            onPressed: () => unawaited(fetchRate()),
                            child: const Text('Try again'),
                          ),
                      ]),
                    ),
                ],
                // A ready form per service writes the line: no typing
                // of descriptions, nights or totals.
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.xs,
                    children: [
                      for (final s in InvoiceService.values)
                        OutlinedButton.icon(
                          key: ValueKey('invoice-add-${s.name}'),
                          icon: const Icon(Icons.add, size: 15),
                          label: Text(s.label),
                          onPressed: () async {
                            final made =
                                await showInvoiceServiceFormWithCost(
                                context, s,
                                packages: umrahPackages,
                                // Every price in the form is typed in
                                // the invoice's currency (SAR on a SAR
                                // invoice), and comes back in it.
                                currency: currency,
                                rate: foreign() ? fxRateNow() : 0,
                                costing: canCost(me, 'add') &&
                                    canSeeProfit(me),
                                // The vendor box only for a login that
                                // may post the bill it promises.
                                vendorLink: canAllocateCosts(me),
                                customerName: agency.text.trim().isNotEmpty
                                    ? agency.text.trim()
                                    : name.text.trim());
                            if (made == null || made.lines.isEmpty) return;
                            pickedTravellers.addAll(made.travellers);
                            final lines = made.lines;
                            setLocal(() {
                              // The empty first row gives way.
                              items.removeWhere((r) =>
                                  r.$1.text.trim().isEmpty &&
                                  r.$3.text.trim().isEmpty);
                              for (final l in lines) {
                                final shown = [
                                  for (final d in l.details)
                                    if (d.label != kRupeeSourceLabel) d,
                                ];
                                final cur = currency;
                                addItem(
                                    title: l.title,
                                    qty: l.qty,
                                    // Already in the invoice's currency.
                                    unit: l.unitPkr,
                                    details: l.details,
                                    // A price turned from rupees keeps
                                    // them, to follow the invoice's rate.
                                    source: foreign()
                                        ? rupeeSourceOf(l)
                                        : null,
                                    // Priced again, its printed sum
                                    // (a hotel's rate × rooms × nights)
                                    // is worked at the new price
                                    // (review RV-INV-1).
                                    detailsFor: (u) =>
                                        factsAtPrice(shown, u, cur));
                              }
                              if (made.cost != null && items.isNotEmpty) {
                                lineCosts[items[items.length -
                                        lines.length]
                                    .$1] = made.cost!;
                              }
                              if (category.text.trim().isEmpty) {
                                category.text = s.category;
                              }
                              // The first service added names the
                              // category, unless staff chose one.
                              if (!categoryPicked) {
                                dept = categoryOfService(s);
                                categoryPicked = true;
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                for (final (i, row) in items.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.sm),
                    // Layout restructure (§2.4): below ~520px of
                    // dialog width the qty/price stack under the
                    // description instead of squeezing into it.
                    // Same controllers, same keys, same handlers.
                    child: LayoutBuilder(builder: (context, box) {
                      // A hotel line's rooms, nights, persons and basis
                      // under its description (owner, 22 Dec), read from
                      // the facts the line carries while its wording is
                      // as the form wrote it. They are edited on the
                      // line's own form, booking or quotation, not here.
                      final kept = lineDetails[row.$1];
                      final stayLine = kept != null &&
                              (kept.$1.trim() == row.$1.text.trim() ||
                                  (lineRows[row.$1] ?? '').isNotEmpty)
                          ? InvoiceItem(
                              title: row.$1.text, unitPkr: 0, details: kept.$2)
                          : null;
                      final stay = stayLine != null && isHotelLine(stayLine)
                          ? [
                              hotelStayFacts(
                                  rooms: roomsStatedOnInvoiceLine(stayLine),
                                  nights: nightsStatedOnInvoiceLine(stayLine),
                                  persons: personsOnInvoiceLine(stayLine)),
                              if (hotelModeOfInvoiceLine(stayLine)
                                  case final m?)
                                m.label,
                            ].join(' · ')
                          : null;
                      final desc = TextField(
                          key: ValueKey('inv-line-stay-$i'),
                          controller: row.$1,
                          // Feeds the live totals (M-5).
                          onChanged: (_) => setLocal(() {}),
                          decoration: InputDecoration(
                              labelText: 'Item ${i + 1} description',
                              helperText: stay,
                              helperMaxLines: 2,
                              isDense: true));
                      final qty = TextField(
                          controller: row.$2,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setLocal(() {}),
                          decoration: InputDecoration(
                              labelText: 'Qty',
                              // Whole numbers only: what is counted is
                              // what is saved.
                              errorText: invoiceQty(row.$2.text).error == null
                                  ? null
                                  : 'Whole number',
                              isDense: true));
                      // The shared money field: "250,000" parses as
                      // 250000 with a live preview. The old plain
                      // field fed `int.tryParse ?? 0` at save — a
                      // comma-typed price posted to the ledger as
                      // Rs 0 under a "saved and posted" message.
                      final price = MoneyField(
                        // Keyed by the row's own controller: when a
                        // row above is removed, the field state must
                        // follow its controller, not its position.
                        key: ValueKey(row.$3),
                        label: 'Price $currency',
                        currency: currency,
                        // How the line total is worked out.
                        below: () {
                          final q = invoiceQty(row.$2.text).qty ?? 0;
                          final u = parseMoneyInput(row.$3.text).value ?? 0;
                          return q > 1 && u > 0
                              ? '$q × ${MoneyFormat().format(u)} = '
                                  '$currency ${MoneyFormat().format(money2(q * u))}'
                              : '';
                        }(),
                        controller: row.$3,
                        hintText: 'e.g. 250,000',
                        onChanged: (_) => setLocal(() {}),
                      );
                      final remove = IconButton(
                        onPressed: items.length == 1
                            ? null
                            : () => setLocal(() => items.removeAt(i)),
                        icon: const Icon(Icons.close, size: 16),
                      );
                      if (box.maxWidth < 520) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            desc,
                            const SizedBox(height: AppSpace.sm),
                            Row(children: [
                              SizedBox(width: 62, child: qty),
                              const SizedBox(width: 8),
                              Expanded(child: price),
                              remove,
                            ]),
                          ],
                        );
                      }
                      return Row(children: [
                        Expanded(flex: 4, child: desc),
                        const SizedBox(width: 8),
                        SizedBox(width: 62, child: qty),
                        const SizedBox(width: 8),
                        SizedBox(width: 150, child: price),
                        remove,
                      ]);
                    }),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(spacing: 4, children: [
                    TextButton.icon(
                      onPressed: () => setLocal(addItem),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add line'),
                    ),
                    TextButton.icon(
                      key: const ValueKey('invoice-add-from-rates'),
                      onPressed: () => addFromRates(context, setLocal),
                      icon: const Icon(Icons.price_change_outlined, size: 16),
                      label: const Text('Add from Service Rates'),
                    ),
                  ]),
                ),
                const SizedBox(height: AppSpace.sm),
                if (dept == 'umrah')
                  InvoiceTravelDetails(travel: travel),
                Container(
                  padding: const EdgeInsets.all(AppSpace.sm),
                  decoration: BoxDecoration(
                    color: cc.mist,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: cc.line),
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('ADD TRAVELLERS',
                        style: AppType.eyebrow(color: cc.textTertiary)),
                    const SizedBox(height: 6),
                    Wrap(spacing: AppSpace.sm, runSpacing: 6, children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('invoice-pick-imported'),
                      icon: const Icon(Icons.playlist_add_check, size: 16),
                      label: const Text('Select imported travellers'),
                      onPressed: () => addImported(context, setLocal),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('invoice-type-travellers'),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Add manually'),
                      onPressed: () async {
                        final typed = await askTypedTravellers(context);
                        if (typed == null || typed.isEmpty ||
                            !context.mounted) {
                          return;
                        }
                        await addTravellers(context, setLocal, [
                          for (final t in typed)
                            (name: t.name, passport: t.passport, register: null),
                        ]);
                      },
                    ),
                    for (final import in [false, true])
                    OutlinedButton.icon(
                      key: ValueKey(import
                          ? 'invoice-import-travellers'
                          : 'invoice-add-travellers'),
                      onPressed: () async {
                        // Existing travellers come from the one
                        // register (saved lists and imported sheets);
                        // a new file goes through the list importer.
                        List<ListedTraveller>? chosen;
                        if (import) {
                          final picked = await showDialog<TravellerPick>(
                            context: context,
                            builder: (_) => TravellerListDialog(
                              canManage: true,
                              pickFor: 'this invoice',
                              initialAccountName: name.text.trim(),
                              importFirst: true,
                            ),
                          );
                          chosen = picked?.travellers;
                        } else {
                          chosen = await showTravellerRegister(context,
                              pickFor: 'this invoice',
                              account: name.text.trim(),
                              canManage: true);
                        }
                        if (chosen == null ||
                            chosen.isEmpty ||
                            !context.mounted) {
                          return;
                        }
                        await addTravellers(context, setLocal, [
                          for (final t in chosen)
                            (
                              name: t.name,
                              passport: t.passportNumber,
                              register: t,
                            ),
                        ]);
                      },
                      icon: Icon(
                          import
                              ? Icons.upload_file_outlined
                              : Icons.group_add_outlined,
                          size: 16),
                      label: Text(import
                          ? 'Import a new list'
                          : 'Traveller Register'),
                    ),
                    ]),
                  ]),
                ),
                ]),
                InvoiceEditorSection(
                    no: '4', title: 'Charges, advance and notes', children: [
                AdaptiveRow(spacing: AppSpace.sm, children: [
                  Expanded(
                    child: TextField(
                        controller: discountPct,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setLocal(() {}),
                        decoration: const InputDecoration(
                            labelText: 'Discount %', isDense: true)),
                  ),
                  Expanded(
                    child: MoneyField(
                      label: foreign() ? 'Discount $currency' : 'Discount PKR',
                      currency: currency,
                      controller: discount,
                      hintText: 'e.g. 5,000',
                      onChanged: (_) => setLocal(() {}),
                    ),
                  ),
                  // Margin is costing: Accounts & Finance and the CEO
                  // only. Other logins keep the value already saved.
                  if (staffCan(me, 'accounts.costing'))
                  Expanded(
                    child: MoneyField(
                      label: 'Margin / charges',
                      // Previewed in the invoice's currency (audit SCR-6).
                      currency: currency,
                      controller: margin,
                      hintText: 'e.g. 10,000',
                      onChanged: (_) => setLocal(() {}),
                    ),
                  ),
                  Expanded(
                    child: MoneyField(
                      label: 'Tax / fees',
                      currency: currency,
                      controller: tax,
                      hintText: 'e.g. 2,500',
                      onChanged: (_) => setLocal(() {}),
                    ),
                  ),
                ]),
                const SizedBox(height: AppSpace.md),
                AdaptiveRow(spacing: AppSpace.sm, children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                    MoneyField(
                      label: foreign()
                          ? 'Received so far (PKR)'
                          : 'Paid amount (advance)',
                      controller: paid,
                      // On a SAR/USD/AED invoice money is recorded with
                      // "Receive payment", with its own rate and the
                      // exchange difference; editing the invoice keeps
                      // what was received and never asks to clear it.
                      enabled: !foreign(),
                      hintText: 'e.g. 100,000',
                      onChanged: (_) => setLocal(() {}),
                    ),
                    if (!foreign() && canPostLedger(me)) moneyOnAccount(),
                    ]),
                  ),
                  Expanded(
                    flex: 2,
                    child: TextField(
                        controller: notes,
                        decoration: const InputDecoration(
                            labelText: 'Notes (shown on the PDF)',
                            isDense: true)),
                  ),
                ]),
                const SizedBox(height: AppSpace.md),
                TextField(
                    controller: terms,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText:
                            'Terms & conditions (blank = company '
                            'default)')),
                ]),
                    ],
                  ),
                ),
              )),
              const SizedBox(height: AppSpace.smd),
              // Sticky live-totals footer (layout restructure
              // §2.4) — always visible above the actions.
              liveTotalsBar(),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed:
                  saving ? null : () => Navigator.maybePop(context),
              child: const Text('Cancel')),
          // Owner, 22 Dec: opened from a ledger or statement, the
          // editor alone showed the old plain rows; the current
          // per-traveller costing layout is one tap from here too.
          if (existing != null && canAllocateCosts(me))
            OutlinedButton.icon(
              key: const ValueKey('invoice-editor-costs'),
              icon: const Icon(Icons.price_change_outlined, size: 16),
              label: const Text('Costs and vendors'),
              onPressed:
                  saving ? null : () => showInvoiceCosts(context, existing),
            ),
          FilledButton(
            key: const ValueKey('invoice-save'),
            onPressed: saveNow = saving ? null : () async {
              // A second press in the same moment is not a second save.
              if (saving) return;
              // Every amount goes through the one money parser. A
              // comma-typed price ("250,000") now saves as 250000;
              // an amount that cannot be read BLOCKS the save with
              // the reason at the top of the form. The old
              // `int.tryParse ?? 0` posted such lines to the ledger
              // as Rs 0 under a "saved and posted" message.
              if (name.text.trim().isEmpty) {
                setLocal(() => showFormError(isB2b
                    ? 'Enter the agent name — the invoice is issued '
                        'to them.'
                    : 'Enter the customer name — the invoice is '
                        'issued to them.'));
                return;
              }
              final parsedItems = <InvoiceItem>[];
              // The row of each line, to turn a rupee-priced one again
              // at the rate the server stamps.
              final parsedRows = <(TextEditingController,
                  TextEditingController, TextEditingController)>[];
              for (final (i, row) in items.indexed) {
                if (row.$1.text.trim().isEmpty) {
                  final left = parseMoneyInput(row.$3.text).value ?? 0;
                  if (left <= 0) continue;
                  setLocal(() => showFormError(
                      'Line ${i + 1} has a price of ${money(left)} but no '
                      'description. Write what it is for, or remove the '
                      'line.'));
                  return;
                }
                // The same whole number the live total counts (INV-7).
                final qtyP = invoiceQty(row.$2.text);
                if (qtyP.error != null) {
                  setLocal(() => showFormError(
                      'Line ${i + 1} quantity: ${qtyP.error}'));
                  return;
                }
                final priceP = parseMoneyInput(row.$3.text);
                if (priceP.isEmpty) {
                  setLocal(() => showFormError(
                      'Line ${i + 1} ("${row.$1.text.trim()}") needs '
                      'a price — a line saved at Rs 0 posts Rs 0 to '
                      'the ledger.'));
                  return;
                }
                if (!priceP.isValid) {
                  setLocal(() => showFormError(
                      'Line ${i + 1} price: ${priceP.error}'));
                  return;
                }
                final kept = lineDetails[row.$1];
                parsedRows.add(row);
                parsedItems.add(InvoiceItem(
                  title: row.$1.text.trim(),
                  qty: qtyP.qty!,
                  unitPkr: priceP.value!,
                  // An imported traveller's facts stay with the line
                  // when its description is edited.
                  details: kept != null &&
                          (kept.$1.trim() == row.$1.text.trim() ||
                              (lineRows[row.$1] ?? '').isNotEmpty)
                      ? kept.$2
                      : const [],
                  rowId: lineRows[row.$1] ?? '',
                ));
              }
              if (parsedItems.isEmpty) {
                setLocal(() => showFormError(
                    'Add at least one line item with a description '
                    'and a price.'));
                return;
              }
              // Empty means "none" for the optional money fields, as
              // before — but a non-empty amount that does not parse
              // blocks instead of silently becoming Rs 0.
              num? optionalMoney(TextEditingController c, String label) {
                final p = parseMoneyInput(c.text);
                if (!p.isValid) {
                  setLocal(() => showFormError('$label: ${p.error}'));
                  return null;
                }
                return p.value ?? 0;
              }

              final discountAmount = optionalMoney(
                  discount, foreign() ? 'Discount $currency' : 'Discount PKR');
              if (discountAmount == null) return;
              final marginAmount =
                  optionalMoney(margin, 'Margin / charges');
              if (marginAmount == null) return;
              final taxAmount = optionalMoney(tax, 'Tax / fees');
              if (taxAmount == null) return;
              final paidAmount =
                  optionalMoney(paid, 'Paid amount (advance)');
              if (paidAmount == null) return;
              // Judged by the shared decimal parser with a 0–100
              // range, like the Tax screen: the bare tryParse here
              // accepted 150% (a negative invoice total posted to
              // the ledger) and -10% (audit N-4).
              final pctParsed = parseDecimalInput(discountPct.text);
              if (!pctParsed.isValid) {
                setLocal(() => showFormError(
                    'Discount %: ${pctParsed.error} Type the number '
                    'without the % sign, e.g. 2.5.'));
                return;
              }
              final pct = pctParsed.value ?? 0.0;
              if (pct < 0 || pct > 100) {
                setLocal(() => showFormError(
                    'Discount % must be between 0 and 100.'));
                return;
              }
              if (foreign() &&
                  (marginAmount != 0 ||
                      taxAmount != 0 ||
                      paidAmount != (existing?.paidPkr ?? 0) ||
                      pct != 0)) {
                setLocal(() => showFormError('On a $currency invoice, '
                    'add charges and tax as their own lines, give the '
                    'discount as an amount, and record the payment after '
                    'saving. Clear those boxes.'));
                return;
              }
              final boxEmpty = fxRateBox.text.trim().isEmpty;
              if (foreign() && !fxLines && rateError() != null) {
                setLocal(() => showFormError(
                    'Rate of exchange: ${rateError()}'));
                return;
              }
              if (foreign() && !fxLines && fxLoading && boxEmpty) {
                setLocal(() => showFormError('Wait a moment: the rate of '
                    'exchange for ${dayWords()} is still being read.'));
                return;
              }
              if (foreign() &&
                  !fxLines &&
                  boxEmpty &&
                  fxStamp == null &&
                  fxFailed != null) {
                setLocal(() => showFormError('The $currency rate for '
                    '${dayWords()} could not be read. Press Try again beside '
                    'the rate${mayTypeRate() ? ', or type the rate for this '
                        'invoice' : ''}.'));
                return;
              }
              if (foreign() &&
                  !fxLines &&
                  boxEmpty &&
                  (fxStamp == null || fxStamp!.missing)) {
                setLocal(() => showFormError(mayTypeRate()
                    ? 'There is no $currency Daily ROE for ${dayWords()}. '
                        'Type the rate of exchange for this invoice, or ask '
                        'the accounts manager or the CEO to add it in Daily '
                        'ROE Management.'
                    : 'There is no $currency Daily ROE for ${dayWords()}. '
                        'Ask the accounts manager or the CEO to add it in '
                        'Daily ROE Management, then save.'));
                return;
              }
              if (foreign() &&
                  !fxLines &&
                  reasonNeeded() &&
                  fxReason.text.trim().length < 3) {
                setLocal(() => showFormError('Say why this rate is used '
                    '(for example: agreed with the agent). It is kept on '
                    'record with your name.'));
                return;
              }
              // Overpayment guard (audit D2): the Mark-paid path
              // already refuses to receipt more than the balance;
              // the editor did not, so Paid 150,000 on a 100,000
              // invoice saved with a −50,000 balance and posted the
              // full 150,000 as cash. Block it here, before anything
              // posts — same figures InvoiceDoc.totalPkr applies.
              final subtotal = parsedItems.fold<num>(
                  0, (s, item) => s + item.totalPkr);
              final discountTotal =
                  money2((subtotal * pct / 100).round() + discountAmount);
              final totalPkr =
                  subtotal - discountTotal + marginAmount + taxAmount;
              if (!foreign() && paidAmount > totalPkr) {
                setLocal(() => showFormError(
                    'Paid amount (advance) ${formatPkr(paidAmount)} '
                    'is more than the invoice total '
                    '${formatPkr(totalPkr)}. Reduce Paid to the total '
                    'or less — nothing was posted.'));
                return;
              }
              // The same refusals the save itself makes, said before
              // anything is saved or linked. What is not loaded here is
              // left to the save.
              if (existing != null) {
                final now = container.exists(invoicesProvider)
                    ? (container.read(invoicesProvider).value ??
                            const <InvoiceDoc>[])
                        .where((d) => d.id == existing.id)
                        .firstOrNull
                    : null;
                if (now != null &&
                    now.status == 'cancelled' &&
                    existing.status != 'cancelled') {
                  setLocal(() =>
                      showFormError(cancelledMeanwhileText(existing.number)));
                  return;
                }
                // Paid moved while this form was open: its own Paid is
                // out of date, whether or not it was touched.
                if (now != null &&
                    money2(now.paidPkr) != money2(existing.paidPkr) &&
                    money2(paidAmount) != money2(now.paidPkr)) {
                  setLocal(() => showFormError(paidChangedText(
                      existing.number, existing.paidPkr, now.paidPkr)));
                  return;
                }
                final ledger = container.exists(finTxnsProvider)
                    ? container.read(finTxnsProvider).value ??
                        const <FinTxn>[]
                    : const <FinTxn>[];
                final refused = typedPaidError(now ?? existing, paidAmount,
                    applied: appliedToInvoice(existing.number, ledger),
                    own: ownMoneyOf(existing.number, ledger));
                if (refused != null) {
                  setLocal(() => showFormError(refused));
                  return;
                }
              }
              setLocal(() {
                saving = true;
                formError = null;
              });
              if (allocating != null) {
                final allocated = await allocating;
                if (allocated != null) docNumber = allocated;
                offlineNumber = allocated == null;
                if (!context.mounted) return;
              }
              // A foreign invoice: the rate is fixed now, and every
              // price is kept in rupees at it beside the price typed.
              var saveItems = parsedItems;
              var saveDiscount = discountAmount;
              var saveFxRate = existing?.fxRate ?? '';
              // What the invoice comes to in rupees, for its status.
              num statusTotalPkr = totalPkr;
              var saveRateSource = existing?.rateSource ?? '';
              num saveTotalFx = 0;
              if (foreign()) {
                var stamp = fxStamp;
                try {
                  if (!fxLines) {
                    // Stamped for the invoice's own day: the day the
                    // rate was shown for and the ledger checks it on.
                    stamp = await container.read(fxApiProvider).apply(
                        currency,
                        date: invoiceDay(),
                        rate: fxRateBox.text.trim(),
                        reason: fxReason.text.trim(),
                        document: docNumber);
                  }
                } on FxFailure catch (e) {
                  // The server keeps a typed rate only with a reason:
                  // the box to give one is shown, whatever the screen
                  // thought of the rate.
                  final askWhy = e.message.startsWith('Say why');
                  setLocal(() {
                    saving = false;
                    if (askWhy) serverWantsReason = true;
                    showFormError(askWhy
                        ? 'Say why this rate is used, in the box beside the '
                            'rate (for example: agreed with the agent), then '
                            'save. It is kept on record with your name.'
                        : e.message);
                  });
                  return;
                }
                final rate = stamp?.value ?? 0;
                if (rate <= 0) {
                  setLocal(() {
                    saving = false;
                    showFormError('There is no $currency Daily ROE for '
                        '${dayWords()}. Ask the accounts manager or the CEO '
                        'to add it in Daily ROE Management, then save.');
                  });
                  return;
                }
                saveFxRate = stamp!.rate;
                saveRateSource = stamp.source;
                // A line priced from rupees is turned at the rate stamped,
                // so every line is at the invoice's one rate.
                final fxItems = [
                  for (final (k, item) in parsedItems.indexed)
                    () {
                      final src = lineSource[parsedRows[k].$3];
                      if (fxLines ||
                          src == null ||
                          parsedRows[k].$3.text != src.$2) {
                        return item;
                      }
                      final unit = priceFromRupees(src.$1, rate);
                      return InvoiceItem(
                          title: item.title,
                          qty: item.qty,
                          unitPkr: unit,
                          details: src.$3 != null && item.details.isNotEmpty
                              ? src.$3!(unit)
                              : item.details,
                          rowId: item.rowId);
                    }(),
                ];
                if (!fxLines) setLocal(() => reprice(rate));
                // Each line in rupees is qty × price × rate, rounded once:
                // what the live total showed and what the ledger posts.
                saveItems = [
                  for (final (k, i) in fxItems.indexed)
                    InvoiceItem(
                        title: i.title,
                        qty: i.qty,
                        unitPkr: pkrOfLine(k, i.qty, i.unitPkr, rate).unit,
                        unitFx: i.unitPkr,
                        details: i.details,
                        rowId: i.rowId),
                ];
                saveDiscount = money2(discountAmount * rate);
                saveTotalFx = money2(fxItems.fold<num>(
                        0, (a, i) => a + i.totalPkr) -
                    discountAmount);
                statusTotalPkr = money2(saveItems.fold<num>(
                        0, (a, i) => a + i.totalPkr) -
                    saveDiscount);
              } else if (existing != null && existing.isForeign) {
                // Made from a quotation: its rate stands; the foreign
                // total follows the rupee total.
                saveTotalFx = existing.fxRateValue > 0
                    ? money2(totalPkr / existing.fxRateValue)
                    : existing.totalFx;
              }
              final draft = InvoiceDoc(
                currency: foreign() ? currency : existing?.currency ?? 'PKR',
                fxRate: saveFxRate,
                totalFx: saveTotalFx,
                discountFx: foreign() ? discountAmount : 0,
                rateSource: saveRateSource,
                amendments: existing?.amendments ?? const [],
                number: docNumber,
                partyType: isB2b ? 'b2b' : 'b2c',
                customerName: name.text.trim(),
                agencyName: isB2b ? agency.text.trim() : '',
                agentId: isB2b ? agentId : '',
                phone: phone.text.trim(),
                email: email.text.trim(),
                dept: dept,
                serviceCategory: category.text.trim(),
                items: saveItems,
                discountPkr: saveDiscount,
                discountPct: pct,
                marginPkr: marginAmount,
                taxPkr: taxAmount,
                paidPkr: paidAmount,
                // Status is recomputed from the amounts on EVERY
                // save (audit D5): the old rule preserved 'paid' on
                // edit, so reducing Paid below the total left a
                // PAID invoice with a balance owed and no Mark-paid
                // route. 'cancelled' is the one status amounts must
                // never resurrect — it is preserved as-is.
                status: existing?.status == 'cancelled'
                    ? 'cancelled'
                    : paidAmount <= 0
                        ? 'unpaid'
                        : statusTotalPkr > 0 && paidAmount >= statusTotalPkr
                            ? 'paid'
                            : 'partial',
                notes: notes.text.trim(),
                terms: terms.text.trim(),
                // The person who raised it stays its owner when
                // somebody else edits or posts it later.
                createdBy: dealtBy,
                createdAt: existing?.createdAt ?? invoiceDate,
                paidAt: existing?.paidAt,
                quotationNumber: existing?.quotationNumber.isNotEmpty == true
                    ? existing!.quotationNumber
                    : quotationNumber,
                bookingNumber: existing?.bookingNumber.isNotEmpty == true
                    ? existing!.bookingNumber
                    : bookingNumber,
                travel: dept == 'umrah'
                    ? cleanTravel(travel)
                    : existing?.travel ?? const {},
                paymentMethod: existing?.paymentMethod,
              );
              // Status was recomputed from the amounts above (full
              // payment upfront → paid), so the draft IS the
              // document to post — no second status override here.
              var doc = draft;
              // Saving posts sale/tax/advance vouchers to the
              // ledger — read the figures back before they land,
              // like the journal and voucher posts (audit M-2).
              // The live totals help while typing; this is the
              // last look at the exact document about to post.
              // The safeguards: a closed month, and the approval limit.
              final Books books;
              try {
                books = await fetchBooks();
              } catch (e) {
                setLocal(() {
                  saving = false;
                  showFormError('Not saved: the month-end lock could not '
                      'be checked. Try again. ($e)');
                });
                return;
              }
              if (!context.mounted) return;
              if (existing != null &&
                  books.isClosed(existing.createdAt) &&
                  existing.totalPkr != doc.totalPkr) {
                setLocal(() {
                  saving = false;
                  showFormError(
                      '${monthName(monthKey(existing.createdAt!))} is '
                      'closed, so the amount of $docNumber cannot change. '
                      'Ask the CEO to reopen the month, or raise a credit '
                      'in the current month.');
                });
                return;
              }
              // The invoice goes to another account: whoever saves says
              // where the money already received on it belongs, before
              // anything is written.
              InvoiceMoney? received;
              InvoiceMoneyAnswer? answer;
              if (existing != null && moneyMayStay(existing, doc)) {
                try {
                  received = await container
                      .read(adminRepoProvider)
                      .moneyOnMovedInvoice(existing, doc);
                } catch (e) {
                  setLocal(() {
                    saving = false;
                    showFormError(e is StateError
                        ? e.message
                        : 'Not saved: the money received on $docNumber could '
                            'not be read. Try again. ($e)');
                  });
                  return;
                }
                if (!context.mounted) return;
                if (received != null) {
                  answer = await askInvoiceMoney(context, received, doc);
                  if (!context.mounted) return;
                  if (answer == null) {
                    setLocal(() => saving = false);
                    return;
                  }
                  doc = received.invoiceAfter(doc, answer);
                }
              }
              final discountNow = doc.subtotalPkr +
                  doc.marginPkr +
                  doc.taxPkr -
                  doc.totalPkr;
              // Over the limit the invoice waits for approval: its
              // imported travellers are held for it meanwhile, so no
              // other invoice can take them.
              final heldRows = [
                for (final i in doc.items)
                  if (i.rowId.isNotEmpty) i.rowId,
              ];
              if (books.needsApproval(discountNow) && heldRows.isNotEmpty) {
                try {
                  await linkInvoiceTravellers(
                      number: docNumber,
                      ids: heldRows,
                      partyType: doc.partyType,
                      agentId: doc.agentId,
                      agentName: doc.customerName,
                      customerName: doc.customerName,
                      service: serviceCategoryLabel(doc.dept),
                      reserve: true);
                } catch (e) {
                  setLocal(() {
                    saving = false;
                    showFormError('Not sent for approval. $e');
                  });
                  return;
                }
              }
              if (!context.mounted) return;
              if (await queueIfOverLimit(context,
                  books: books,
                  type: 'discount',
                  amountPkr: discountNow,
                  recordId: savedId ?? docNumber,
                  number: docNumber,
                  summary: 'Discount of ${formatPkr(discountNow)} on $docNumber '
                      'for ${name.text.trim()}',
                  payload: {
                    'docId': savedId ?? '',
                    'existingId': savedId,
                    'doc': doc.toMap(),
                    if (received != null) ...{
                      'moneyAnswer': answer!.name,
                      'moneyPkr': received.totalPkr,
                      'moneyFrom': received.from.id,
                      // The part applied with Excess Amount: exchanged for
                      // a receipt of the same amount meanwhile, the total
                      // alone would not tell (money review 6).
                      'moneyAppliedPkr': received.allocatedPkr,
                    },
                    // Applied only while Paid is still what it was.
                    'paidWhenOpened': existing?.paidPkr,
                    // The copy as it was opened: a price or an account
                    // changed since is refused instead of put back (money
                    // review 15).
                    'opened': existing?.toMap(),
                  })) {
                if (context.mounted) Navigator.pop(context);
                return;
              }
              if (!context.mounted) return;
              final sure = await confirmDialog(context,
                  title: 'Save this invoice?',
                  message: 'Invoice $docNumber for ${name.text.trim()} '
                      '— total ${doc.isForeign ? '${doc.currency} ${MoneyFormat().format(doc.totalFx)} (${formatPkr(doc.totalPkr)} at ${doc.fxRate})' : formatPkr(doc.totalPkr)}'
                      '${doc.paidPkr > 0 ? ', paid ${formatPkr(doc.paidPkr)}, balance ${formatPkr(doc.balancePkr)}' : ''} '
                      'will be saved and posted to the ledger.'
                      '${received == null ? '' : ' ${received.decided(answer!)}'}',
                  confirmLabel: 'Save invoice',
                  destructive: false);
              if (!sure || !context.mounted) {
                setLocal(() => saving = false);
                return;
              }
              // The imported travellers on the lines are taken for this
              // invoice first: one another invoice took stops the save.
              final rowIds = [
                for (final i in doc.items)
                  if (i.rowId.isNotEmpty) i.rowId,
              ];
              final hadRows =
                  existing?.items.any((i) => i.rowId.isNotEmpty) ?? false;
              if (rowIds.isNotEmpty || hadRows) {
                try {
                  await linkInvoiceTravellers(
                      number: docNumber,
                      ids: rowIds,
                      partyType: doc.partyType,
                      agentId: doc.agentId,
                      agentName: doc.customerName,
                      customerName: doc.customerName,
                      service: serviceCategoryLabel(doc.dept),
                      amounts: {
                        for (final i in doc.items)
                          if (i.rowId.isNotEmpty) i.rowId: i.totalPkr,
                      });
                } catch (e) {
                  setLocal(() {
                    saving = false;
                    showFormError('Not saved. $e');
                  });
                  return;
                }
              }
              var stored = false;
              try {
                final repo = container.read(adminRepoProvider);
                if (unanswered && existing == null) {
                  savedId = await savedInvoiceId(container, docNumber);
                }
                final saved = received == null
                    ? await repo.saveInvoice(doc,
                        existingId: savedId,
                        paidWhenOpened: existing?.paidPkr,
                        opened: existing)
                    : await repo.saveInvoiceWithMoney(doc,
                        money: received,
                        answer: answer!,
                        paidWhenOpened: existing?.paidPkr,
                        opened: existing);
                savedId = saved.id;
                stored = true;
                // What went with it, or did not: on the card of a new
                // invoice, in a message of its own for a correction.
                final says = <String>[], warns = <String>[];
                void tell(String words, {bool failed = false}) {
                  if (existing == null) {
                    (failed ? warns : says).add(words);
                  } else if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(failed
                        ? failureBar(words,
                            duration: const Duration(seconds: 10))
                        : successBar(words));
                  }
                }
                // Travellers chosen from the register post to the
                // agent/customer account now: status and link only,
                // no money. A failure is said out loud; the invoice
                // itself is saved either way.
                if (pickedTravellers.isNotEmpty) {
                  try {
                    await container.read(travellerListApiProvider).postUse(
                          pickedTravellers,
                          invoice: docNumber,
                          booking: doc.bookingNumber,
                          service: serviceCategoryLabel(doc.dept),
                          accountName: doc.agencyName.isNotEmpty
                              ? doc.agencyName
                              : doc.customerName,
                          accountType:
                              doc.partyType == 'b2b' ? 'agent' : 'customer',
                        );
                    pickedTravellers.clear();
                  } catch (e) {
                    tell('Invoice saved, but the travellers did not post '
                        'to the account: $e', failed: true);
                  }
                }
                // Vendor costs entered with the service lines post
                // to those vendors' ledgers now, linked to this
                // invoice and line. A failure is said out loud; the
                // invoice itself is saved either way, and Costs and
                // vendors can post it by hand.
                final pendingCosts = [
                  for (final (k, row) in parsedRows.indexed)
                    if (lineCosts[row.$1] != null)
                      (link: lineCosts[row.$1]!, lineIndex: k),
                ];
                if (pendingCosts.isNotEmpty) {
                  try {
                    final txns = container.read(finTxnsProvider).value ??
                        await container.read(finTxnsProvider.future) ?? const <FinTxn>[];
                    final perms = container.read(finPermsProvider);
                    final posted = await postServiceCostLinks(
                      writer: container.read(invoiceCostWriterProvider),
                      invoice: doc,
                      invoiceId: saved.id,
                      costs: pendingCosts,
                      existingTxns: txns,
                      by: perms.email,
                      approved: perms.can('approve'),
                    );
                    lineCosts.clear();
                    if (posted.isNotEmpty) {
                      tell('Vendor bill ${posted.join(', ')} posted to the '
                          'vendor ledger.');
                    }
                  } catch (e) {
                    tell(
                        connectionFailed(e)
                            ? 'Invoice saved. The connection failed, so it is '
                                'not known whether its vendor cost was posted. '
                                'Look in Costs and vendors before you add it.'
                            : 'Invoice saved, but the vendor cost did not '
                                'post: ${failureText(e)} Post it from Costs '
                                'and vendors.',
                        failed: true);
                  }
                }
                // The voucher's hotel, transport and flights go on the
                // booking now, not at the next sweep.
                if (doc.kind == 'invoice' &&
                    (doc.travel.isNotEmpty ||
                        (existing?.travel.isNotEmpty ?? false))) {
                  final why = await syncInvoiceTravel(saved.id);
                  if (why != null) {
                    tell('Invoice saved, but the travel details did not reach '
                        'the voucher: $why', failed: true);
                  }
                }
                if (saved.boards.isNotEmpty) tell(saved.boards, failed: true);
                final beside = await onSaved?.call(doc) ?? '';
                if (beside.isNotEmpty) tell(beside, failed: true);
                if (!context.mounted) return;
                if (existing == null) {
                  final after = next?.call();
                  final perms = container.read(finPermsProvider);
                  card = PostedEntry(
                    kind: PostedKind.invoice,
                    number: docNumber,
                    by: perms.email,
                    posted: saved.ledgerPosted,
                    invoice: doc,
                    rows: [
                      if (saved.ledgerPosted)
                        FinTxn(
                            voucher: VoucherType.sale,
                            date: invoiceDate,
                            debitAccountId: kAccountsReceivableId,
                            creditAccountId: '',
                            amountPkr: doc.totalPkr,
                            partyId: doc.agentId,
                            refNo: docNumber,
                            approved: perms.can('approve')),
                    ],
                    says: [
                      ...says,
                      if (offlineNumber)
                        'The server did not answer, so this invoice has a '
                            'time-stamped number instead of the running '
                            'daily number.',
                    ],
                    warns: [
                      if (saved.reason.isNotEmpty) saved.reason,
                      ...warns,
                    ],
                    again: next != null
                        ? after?.open
                        : (context) => showInvoiceEditor(
                            context, ProviderScope.containerOf(context),
                            partyType: partyType),
                    another: after?.label ?? '',
                  );
                  Navigator.pop(context);
                  return;
                }
                Navigator.pop(context);
                // Posted, with something about its advance to be read.
                final note = saved.ledgerPosted && saved.reason.isNotEmpty;
                final plain = saved.ledgerPosted && !note;
                // Green or red, with letters that read on it at night too.
                ScaffoldMessenger.of(context).showSnackBar(
                    (plain ? successBar : failureBar)(
                  '${saved.ledgerPosted ? 'Invoice $docNumber saved and posted to the '
                          'ledger.${note ? ' ${saved.reason}' : ''}' : 'Invoice $docNumber SAVED, but NOT posted to '
                          'the ledger. ${saved.reason}'}'
                      '${received == null ? '' : ' ${received.done(answer!)}'}',
                  duration: Duration(seconds: plain ? 3 : 10),
                ));
              } catch (e) {
                // The document itself did not save. Re-arm the button —
                // and say so, rather than leaving the operator to guess
                // from a button that quietly became pressable again.
                // A refusal in words is told in its words; a denial and
                // a lost connection in plain words, not the database's.
                // Without an answer it may be saved all the same.
                final why = failureText(e);
                final noAnswer = connectionFailed(e);
                setLocal(() {
                  saving = false;
                  unanswered = unanswered || noAnswer;
                  showFormError(noAnswer
                      ? 'The connection failed, so it is not known whether '
                          'the invoice was saved. Press Save invoice again: '
                          'it is not saved twice.'
                      : why.startsWith('Nothing was saved')
                          ? why
                          : 'Invoice not saved: $why');
                });
                if (existing == null && !noAnswer && rowIds.isNotEmpty) {
                  // Nothing was saved: the travellers go back. Without an
                  // answer they stay on what may be saved; the server frees
                  // those of an invoice that never was.
                  unawaited(linkInvoiceTravellers(
                          number: docNumber,
                          ids: const [],
                          partyType: doc.partyType)
                      .catchError((_) {}));
                }
                if (existing != null && !stored && (rowIds.isNotEmpty || hadRows)) {
                  // The invoice is as it was, so its travellers are too.
                  unawaited(linkInvoiceTravellers(
                      number: docNumber,
                      ids: [
                        for (final i in existing.items)
                          if (i.rowId.isNotEmpty) i.rowId,
                      ],
                      partyType: existing.partyType,
                      agentId: existing.agentId,
                      agentName: existing.customerName,
                      customerName: existing.customerName,
                      service: serviceCategoryLabel(existing.dept),
                      amounts: {
                        for (final i in existing.items)
                          if (i.rowId.isNotEmpty) i.rowId: i.totalPkr,
                      }).catchError((_) {}));
                }
              }
            },
            child: Tooltip(
                message: 'Ctrl+Enter',
                child: Text(saving ? 'Saving…' : 'Save invoice')),
          ),
        ],
      ),
      ),
      ),
      );
      },
    ),
  );
  if (card case final posted?) await place.show(posted);
}


bool phoneEditor(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 640;

/// The navy band at the top of the invoice editor.
class InvoiceEditorHeader extends StatelessWidget {
  const InvoiceEditorHeader(
      {super.key,
      required this.title,
      required this.sub,
      required this.pill,
      required this.onClose});
  final String title;
  final String sub;
  final String pill;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              colors: [Color(0xFF102748), Color(0xFF004577)]),
        ),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.receipt_long_outlined,
                color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.h2Page().copyWith(
                          color: Colors.white, fontSize: 18)),
                  const SizedBox(height: 2),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(
                          color: Colors.white.withValues(alpha: .75))),
                ]),
          ),
          if (!phoneEditor(context))
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(20)),
              child: Text(pill,
                  style: AppType.eyebrow(color: Colors.white)),
            ),
          IconButton(
            key: const ValueKey('invoice-editor-close'),
            tooltip: 'Close',
            onPressed: onClose,
            icon: const Icon(Icons.close, color: Colors.white),
          ),
        ]),
      );
}

/// One numbered white card of the invoice editor.
class InvoiceEditorSection extends StatelessWidget {
  const InvoiceEditorSection(
      {super.key,
      required this.no,
      required this.title,
      this.hint = '',
      required this.children});
  final String no;
  final String title;
  final String hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: AppSpace.md),
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cc.line),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                      color: Color(0xFF102748), shape: BoxShape.circle),
                  child: Text(no,
                      style: AppType.bodySmall(color: Colors.white)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(title,
                        style: AppType.h3().copyWith(fontSize: 15))),
              ]),
              if (hint.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(hint,
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ],
              const SizedBox(height: AppSpace.smd),
              ...children,
            ]),
      );
}

/// True when one of [titles] already bills this traveller: the same
/// passport, or the same name when no passport is known.
bool travellerAlreadyBilled(
    List<String> titles, String name, String passport) {
  final n = name.trim().toLowerCase();
  final p = passport.trim().toLowerCase();
  if (n.isEmpty) return false;
  return titles.any((raw) {
    final t = raw.toLowerCase();
    if (p.isNotEmpty && t.contains('passport $p')) return true;
    final parts = [for (final x in t.split(' · ')) x.trim()];
    return parts.contains(n) &&
        (p.isEmpty || !parts.any((x) => x.startsWith('passport ')));
  });
}

/// "Name, passport" on each line, as typed by staff.
List<({String name, String passport})> parseTypedTravellers(String text) {
  final out = <({String name, String passport})>[];
  final seen = <String>{};
  for (final line in text.split('\n')) {
    final cut = line.split(RegExp(r'[,;\t]'));
    final name = cut.first.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) continue;
    final passport = cut.length > 1 ? cut[1].trim().toUpperCase() : '';
    final key = passport.isNotEmpty ? passport : name.toLowerCase();
    if (seen.add(key)) out.add((name: name, passport: passport));
  }
  return out;
}

/// Names typed by hand, one traveller per line.
Future<List<({String name, String passport})>?> askTypedTravellers(
    BuildContext context) {
  final box = TextEditingController();
  return showDialog<List<({String name, String passport})>>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) {
        final n = parseTypedTravellers(box.text).length;
        return AlertDialog(
          title: const Text('Type the travellers'),
          content: SingleChildScrollView(child: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'One traveller on each line. The passport number may '
                  'follow the name after a comma.',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('typed-travellers'),
                controller: box,
                autofocus: true,
                minLines: 6,
                maxLines: 12,
                onChanged: (_) => setLocal(() {}),
                decoration: const InputDecoration(
                    hintText: 'Ali Raza, AB1234567\nSara Raza',
                    border: OutlineInputBorder()),
              ),
            ]),
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              key: const ValueKey('typed-travellers-add'),
              onPressed: n == 0
                  ? null
                  : () => Navigator.pop(
                      context, parseTypedTravellers(box.text)),
              child: Text(n == 0
                  ? 'Add travellers'
                  : 'Add $n traveller${n == 1 ? '' : 's'}'),
            ),
          ],
        );
      },
    ),
  );
}

/// One invoice line for one traveller.
String travellerLineTitle(String service, String name, String passport) =>
    '$service · $name${passport.isEmpty ? '' : ' · Passport $passport'}';

/// What the lines for [count] travellers say and cost: the service in
/// words and one rate for each (0 = typed line by line afterwards).
Future<({String service, num ratePkr})?> askTravellerLineRate(
    BuildContext context,
    {required int count,
    required String service,
    num ratePkr = 0,

    /// The invoice's currency: the rate is typed in it.
    String currency = 'PKR'}) {
  final what = TextEditingController(text: service);
  final rate = TextEditingController(text: ratePkr > 0 ? '$ratePkr' : '');
  return showDialog<({String service, num ratePkr})>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('$count traveller${count == 1 ? '' : 's'} to add'),
      content: SingleChildScrollView(child: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const ValueKey('traveller-line-service'),
            controller: what,
            decoration: const InputDecoration(
                labelText: 'Service on each line',
                hintText: 'Umrah visa 18 days'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('traveller-line-rate'),
            controller: rate,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
            ],
            decoration: InputDecoration(
                labelText: 'Rate for each ($currency)',
                helperText: 'Leave empty to type each rate on its line.'),
          ),
        ]),
      )),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('traveller-line-add'),
          onPressed: () => Navigator.pop(context, (
            service: what.text.trim().isEmpty ? service : what.text.trim(),
            ratePkr: parseAmount(rate.text) ?? 0,
          )),
          child: const Text('Add lines'),
        ),
      ],
    ),
  );
}
