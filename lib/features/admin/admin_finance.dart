import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/csv_import.dart';
import '../../core/utils/export/exporter.dart';
import '../../data/finance_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';

/// Accounts department: full travel-agency accounting — chart of
/// accounts, double-entry vouchers, customer/vendor ledgers with aging,
/// file costing and live reports (trial balance, P&L, cash book).

final _n = NumberFormat('#,##0');
String _rs(int v) =>
    v < 0 ? '(Rs ${_n.format(-v)})' : 'Rs ${_n.format(v)}';
final _dFmt = DateFormat('d MMM yy');
String _d(DateTime? d) => d == null ? '—' : _dFmt.format(d);

const _depts = ['umrah', 'tours', 'visas', 'ticketing', 'hotels', 'transport'];

class AdminFinanceSection extends ConsumerStatefulWidget {
  const AdminFinanceSection({super.key});

  @override
  ConsumerState<AdminFinanceSection> createState() =>
      _AdminFinanceSectionState();
}

class _AdminFinanceSectionState extends ConsumerState<AdminFinanceSection> {
  bool _seedTried = false;

  @override
  Widget build(BuildContext context) {
    // First run: lay down the travel chart of accounts automatically.
    final accounts = ref.watch(finAccountsProvider);
    if (!_seedTried && accounts.hasValue && accounts.value!.isEmpty) {
      _seedTried = true;
      Future.microtask(seedDefaultAccounts);
    }
    return DefaultTabController(
      length: 6,
      child: Column(
        children: [
          const TabBar(
            isScrollable: true,
            labelColor: AppColors.ink900,
            indicatorColor: AppColors.gold500,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Vouchers'),
              Tab(text: 'Customers & Vendors'),
              Tab(text: 'File Costing'),
              Tab(text: 'Chart of Accounts'),
              Tab(text: 'Reports'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                const _OverviewTab(),
                const _VouchersTab(),
                const _PartiesTab(),
                const _FilesTab(),
                const _AccountsTab(),
                const _ReportsTab(),
              ],
            ),
          ),
        ],
      ),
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
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    final parties = ref.watch(partiesProvider).value ?? const [];
    final files = ref.watch(bookingFilesProvider).value ?? const [];

    final cashAccounts =
        accounts.where((a) => a.isCash && a.enabled).toList();
    final cashTotal = cashAccounts.fold(
        0, (sum, a) => sum + accountDisplayBalance(a, txns));
    final receivable = parties
        .where((p) => p.isCustomer && p.enabled)
        .fold(0, (sum, p) => sum + partyBalance(p, txns));
    final payable = parties
        .where((p) => !p.isCustomer && p.enabled)
        .fold(0, (sum, p) => sum + partyBalance(p, txns));

    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final pnl = profitAndLoss(accounts, txns, monthStart, now);
    final openFiles = files.where((f) => f.status == 'open').toList();
    final fileProfit = files.fold(0, (sum, f) => sum + f.profit);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.md,
            children: [
              _Kpi('Cash & Bank', _rs(cashTotal),
                  Icons.account_balance_wallet_outlined, AppColors.ink500),
              _Kpi('Receivable (customers owe)', _rs(receivable),
                  Icons.call_received, AppColors.success),
              _Kpi('Payable (we owe vendors)', _rs(payable),
                  Icons.call_made, AppColors.error),
              _Kpi('Income · this month', _rs(pnl.totalIncome),
                  Icons.trending_up, AppColors.success),
              _Kpi('Expenses · this month', _rs(pnl.totalExpenses),
                  Icons.trending_down, AppColors.error),
              _Kpi('Net profit · this month', _rs(pnl.netProfit),
                  Icons.equalizer, AppColors.gold700),
              _Kpi('Open files', '${openFiles.length}',
                  Icons.folder_open_outlined, AppColors.ink800),
              _Kpi('Margin on all files', _rs(fileProfit),
                  Icons.pie_chart_outline, AppColors.gold700),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _PanelCard(
                  title: 'CASH & BANK BALANCES',
                  child: Column(children: [
                    for (final a in cashAccounts)
                      _row(a.name,
                          _rs(accountDisplayBalance(a, txns))),
                    if (cashAccounts.isEmpty)
                      Text('Setting up your chart of accounts…',
                          style: AppType.bodySmall()),
                  ]),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: _PanelCard(
                  title: 'SALES BY DEPARTMENT · THIS MONTH',
                  child: Column(children: [
                    for (final e in pnl.income.entries
                        .where((e) => e.key.group == 'Sales'))
                      _row(e.key.name, _rs(e.value)),
                    if (pnl.income.entries
                        .where((e) => e.key.group == 'Sales')
                        .isEmpty)
                      Text('No sales vouchers this month yet.',
                          style: AppType.bodySmall()),
                  ]),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppType.bodySmall()),
            Text(value,
                style: AppType.h3().copyWith(fontSize: 14)),
          ],
        ),
      );
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(AppSpace.md + 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadows.rest,
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 17)),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: AppColors.textTertiary)
                      .copyWith(fontSize: 11)),
            ],
          ),
        ),
      ]),
    );
  }
}

class _PanelCard extends StatelessWidget {
  const _PanelCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
        boxShadow: AppShadows.rest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppType.eyebrow(color: AppColors.gold600)),
          const SizedBox(height: AppSpace.sm),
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
  const _VouchersTab();

  @override
  ConsumerState<_VouchersTab> createState() => _VouchersTabState();
}

class _VouchersTabState extends ConsumerState<_VouchersTab> {
  VoucherType? _filter;

  @override
  Widget build(BuildContext context) {
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    final accounts = ref.watch(finAccountsProvider).value ?? const [];
    final parties = ref.watch(partiesProvider).value ?? const [];
    final byId = {for (final a in accounts) a.id: a};
    final partyById = {for (final p in parties) p.id: p};
    final shown = _filter == null
        ? txns
        : txns.where((t) => t.voucher == _filter).toList();

    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        children: [
          Row(children: [
            PopupMenuButton<VoucherType>(
              onSelected: (t) => showDialog<void>(
                  context: context,
                  builder: (_) => _VoucherDialog(type: t)),
              itemBuilder: (context) => [
                for (final t in VoucherType.values)
                  PopupMenuItem(
                    value: t,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(t.label),
                      subtitle: Text(t.hint,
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
                  Text('New Voucher',
                      style: AppType.button()
                          .copyWith(fontSize: 13, color: Colors.white)),
                ]),
              ),
            ),
            const SizedBox(width: AppSpace.md),
            DropdownButton<VoucherType?>(
              value: _filter,
              hint: const Text('All types'),
              underline: const SizedBox(),
              items: [
                const DropdownMenuItem(
                    value: null, child: Text('All types')),
                for (final t in VoucherType.values)
                  DropdownMenuItem(value: t, child: Text(t.label)),
              ],
              onChanged: (t) => setState(() => _filter = t),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Export CSV (Excel)',
              onPressed: () => _export(shown, byId, partyById, csv: true),
              icon: const Icon(Icons.grid_on_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'Export / print PDF',
              onPressed: () =>
                  _export(shown, byId, partyById, csv: false),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
            ),
          ]),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text(
                        'No vouchers yet — use "New Voucher" to record '
                        'sales, receipts, bills, payments and expenses.',
                        textAlign: TextAlign.center,
                        style: AppType.bodySmall()))
                : ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final t = shown[i];
                      final party =
                          t.partyId == null ? null : partyById[t.partyId];
                      return _VoucherTile(
                          txn: t,
                          debit: byId[t.debitAccountId]?.name ?? '?',
                          credit: byId[t.creditAccountId]?.name ?? '?',
                          partyName: party?.name);
                    },
                  ),
          ),
        ],
      ),
    );
  }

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
          t.voided ? 'VOID' : '',
        ]
    ];
    return csv
        ? exportCsv('mavensfly-vouchers.csv', headers, rows)
        : exportPdf('Voucher Register', headers, rows);
  }
}

Color _voucherColor(VoucherType t) => switch (t) {
      VoucherType.sale => AppColors.success,
      VoucherType.receipt => AppColors.ink500,
      VoucherType.bill => AppColors.error,
      VoucherType.payment => AppColors.gold700,
      VoucherType.expense => AppColors.error,
      VoucherType.transfer => AppColors.ink800,
      VoucherType.journal => AppColors.textTertiary,
    };

class _VoucherTile extends ConsumerWidget {
  const _VoucherTile(
      {required this.txn,
      required this.debit,
      required this.credit,
      this.partyName});

  final FinTxn txn;
  final String debit;
  final String credit;
  final String? partyName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = _voucherColor(txn.voucher);
    return Card(
      child: ListTile(
        dense: true,
        leading: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(txn.voucher.label.toUpperCase(),
              style: AppType.eyebrow(color: color)
                  .copyWith(fontSize: 9, letterSpacing: 1)),
        ),
        title: Text(
          [
            ?partyName,
            if (txn.description.isNotEmpty) txn.description,
            if (partyName == null && txn.description.isEmpty)
              '$debit ← $credit',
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
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(_rs(txn.amountPkr),
              style: AppType.h3().copyWith(
                  fontSize: 15,
                  color: txn.voided
                      ? AppColors.textTertiary
                      : AppColors.textPrimary,
                  decoration:
                      txn.voided ? TextDecoration.lineThrough : null)),
          if (!txn.voided)
            IconButton(
              iconSize: 16,
              tooltip: 'Void voucher (kept for audit)',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Void this voucher?'),
                  content: Text(
                      '${txn.voucher.label} of ${_rs(txn.amountPkr)} will '
                      'be excluded from all balances and reports, but '
                      'stays visible for the audit trail.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel')),
                    FilledButton(
                      onPressed: () async {
                        await ref.read(adminRepoProvider).saveDoc(
                            'finTxns', txn.id, {'voided': true},
                            logAs: 'Voucher ${txn.refNo} voided');
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Void'),
                    ),
                  ],
                ),
              ),
              icon: const Icon(Icons.block, color: AppColors.error),
            ),
        ]),
      ),
    );
  }
}

/// One dialog for all voucher types — shows exactly the fields the
/// selected voucher needs and writes the correct debit/credit pair.
class _VoucherDialog extends ConsumerStatefulWidget {
  const _VoucherDialog({required this.type});

  final VoucherType type;

  @override
  ConsumerState<_VoucherDialog> createState() => _VoucherDialogState();
}

class _VoucherDialogState extends ConsumerState<_VoucherDialog> {
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  DateTime _date = DateTime.now();
  String? _partyId;
  String _dept = 'umrah';
  String _cashAccountId = kCashId;
  String? _debitId;
  String? _creditId;
  bool _saving = false;

  VoucherType get type => widget.type;

  @override
  void dispose() {
    _amount.dispose();
    _desc.dispose();
    super.dispose();
  }

  bool get _needsCustomer =>
      type == VoucherType.sale || type == VoucherType.receipt;
  bool get _needsVendor =>
      type == VoucherType.bill || type == VoucherType.payment;
  bool get _needsCash =>
      type == VoucherType.receipt ||
      type == VoucherType.payment ||
      type == VoucherType.expense;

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
            p.enabled && (p.isCustomer ? _needsCustomer : _needsVendor))
        .toList();

    return AlertDialog(
      title: Text('New ${type.label}'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(type.hint, style: AppType.bodySmall()),
              const SizedBox(height: AppSpace.md),
              // Date
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (d != null) setState(() => _date = d);
                },
                icon: const Icon(Icons.event, size: 16),
                label: Text(_d(_date)),
              ),
              const SizedBox(height: AppSpace.md),
              if (_needsCustomer || _needsVendor) ...[
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _partyId,
                      decoration: InputDecoration(
                          labelText:
                              _needsCustomer ? 'Customer *' : 'Vendor *'),
                      items: [
                        for (final p in partyList)
                          DropdownMenuItem(
                              value: p.id, child: Text(p.name)),
                      ],
                      onChanged: (v) => setState(() => _partyId = v),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  IconButton(
                    tooltip: _needsCustomer
                        ? 'New customer'
                        : 'New vendor',
                    onPressed: () => showPartyDialog(context, ref, null,
                        forceType:
                            _needsCustomer ? 'customer' : 'vendor'),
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
                      const InputDecoration(labelText: 'Department'),
                  items: [
                    for (final d in _depts)
                      DropdownMenuItem(
                          value: d,
                          child: Text(Department.byId(d).label)),
                  ],
                  onChanged: (v) =>
                      setState(() => _dept = v ?? 'umrah'),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              if (_needsCash) ...[
                DropdownButtonFormField<String>(
                  initialValue: cashAccounts
                          .any((a) => a.id == _cashAccountId)
                      ? _cashAccountId
                      : (cashAccounts.isEmpty
                          ? null
                          : cashAccounts.first.id),
                  decoration: const InputDecoration(
                      labelText: 'Cash / bank account'),
                  items: [
                    for (final a in cashAccounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) =>
                      setState(() => _cashAccountId = v ?? kCashId),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              if (type == VoucherType.expense) ...[
                DropdownButtonFormField<String>(
                  initialValue: _debitId,
                  decoration: const InputDecoration(
                      labelText: 'Expense account *'),
                  items: [
                    for (final a in expenseAccounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => setState(() => _debitId = v),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              if (type == VoucherType.transfer) ...[
                DropdownButtonFormField<String>(
                  initialValue: _creditId,
                  decoration:
                      const InputDecoration(labelText: 'From account *'),
                  items: [
                    for (final a in cashAccounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => setState(() => _creditId = v),
                ),
                const SizedBox(height: AppSpace.md),
                DropdownButtonFormField<String>(
                  initialValue: _debitId,
                  decoration:
                      const InputDecoration(labelText: 'To account *'),
                  items: [
                    for (final a in cashAccounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => setState(() => _debitId = v),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              if (type == VoucherType.journal) ...[
                DropdownButtonFormField<String>(
                  initialValue: _debitId,
                  decoration: const InputDecoration(
                      labelText: 'Debit account *'),
                  items: [
                    for (final a in accounts.where((a) => a.enabled))
                      DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.type.label})')),
                  ],
                  onChanged: (v) => setState(() => _debitId = v),
                ),
                const SizedBox(height: AppSpace.md),
                DropdownButtonFormField<String>(
                  initialValue: _creditId,
                  decoration: const InputDecoration(
                      labelText: 'Credit account *'),
                  items: [
                    for (final a in accounts.where((a) => a.enabled))
                      DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.type.label})')),
                  ],
                  onChanged: (v) => setState(() => _creditId = v),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Amount (PKR) *', prefixText: 'Rs '),
              ),
              const SizedBox(height: AppSpace.md),
              TextField(
                controller: _desc,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Description / narration'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving ? null : () => _save(context),
          child: Text(_saving ? 'Saving…' : 'Save Voucher'),
        ),
      ],
    );
  }

  Future<void> _save(BuildContext context) async {
    final amount = int.tryParse(_amount.text.replaceAll(',', '').trim());
    String? error;
    if (amount == null || amount <= 0) {
      error = 'Enter a valid amount.';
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
    }
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    setState(() => _saving = true);
    // Guarantee the control accounts exist before posting.
    await seedDefaultAccounts();
    final (debit, credit) = switch (type) {
      VoucherType.sale => (kAccountsReceivableId, salesAccountFor(_dept)),
      VoucherType.receipt => (_cashAccountId, kAccountsReceivableId),
      VoucherType.bill => (cosAccountFor(_dept), kAccountsPayableId),
      VoucherType.payment => (kAccountsPayableId, _cashAccountId),
      VoucherType.expense => (_debitId!, _cashAccountId),
      VoucherType.transfer => (_debitId!, _creditId!),
      VoucherType.journal => (_debitId!, _creditId!),
    };
    final now = DateTime.now();
    final refNo = 'MF-VCH-'
        '${now.year % 100}${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}-'
        '${(now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0')}';
    final txn = FinTxn(
      voucher: type,
      date: _date,
      debitAccountId: debit,
      creditAccountId: credit,
      amountPkr: amount!,
      partyId: _partyId,
      dept: (type == VoucherType.sale || type == VoucherType.bill)
          ? _dept
          : null,
      description: _desc.text.trim(),
      refNo: refNo,
    );
    try {
      await ref.read(adminRepoProvider).saveDoc(
          'finTxns', null, txn.toMap(),
          logAs: '${type.label} $refNo — ${_rs(amount)}');
      if (context.mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// ---------------------------------------------------------------------------
// Customers & Vendors
// ---------------------------------------------------------------------------

class _PartiesTab extends ConsumerStatefulWidget {
  const _PartiesTab();

  @override
  ConsumerState<_PartiesTab> createState() => _PartiesTabState();
}

class _PartiesTabState extends ConsumerState<_PartiesTab> {
  String _type = 'customer';

  @override
  Widget build(BuildContext context) {
    final parties = ref.watch(partiesProvider).value ?? const [];
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    final shown = parties
        .where((p) => p.type == _type && p.enabled)
        .toList(growable: false);

    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        children: [
          Row(children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                    value: 'customer',
                    label: Text('Customers'),
                    icon: Icon(Icons.person_outline, size: 16)),
                ButtonSegment(
                    value: 'vendor',
                    label: Text('Vendors / Suppliers'),
                    icon: Icon(Icons.storefront_outlined, size: 16)),
              ],
              selected: {_type},
              onSelectionChanged: (s) =>
                  setState(() => _type = s.first),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Import from Excel/CSV '
                  '(columns: name, phone, note, openingPkr)',
              onPressed: () => _importParties(context),
              icon: const Icon(Icons.upload_file_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'Export CSV (Excel)',
              onPressed: () => _exportParties(csv: true),
              icon: const Icon(Icons.grid_on_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'Export / print PDF',
              onPressed: () => _exportParties(csv: false),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
            ),
            const SizedBox(width: AppSpace.sm),
            FilledButton.icon(
              onPressed: () => showPartyDialog(context, ref, null,
                  forceType: _type),
              icon: const Icon(Icons.add, size: 18),
              label: Text(
                  _type == 'customer' ? 'New Customer' : 'New Vendor'),
            ),
          ]),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text(
                        _type == 'customer'
                            ? 'No customers yet. Customers appear here '
                                'with their receivable balance and full '
                                'ledger statement.'
                            : 'No vendors yet — add your airlines, '
                                'consolidators, hotel suppliers and '
                                'ground operators.',
                        textAlign: TextAlign.center,
                        style: AppType.bodySmall()))
                : ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final p = shown[i];
                      final bal = partyBalance(p, txns);
                      return Card(
                        child: ListTile(
                          dense: true,
                          onTap: () => showDialog<void>(
                              context: context,
                              builder: (_) =>
                                  _PartyStatementDialog(party: p)),
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: AppColors.ink100,
                            child: Text(p.name.isEmpty ? '?' : p.name[0],
                                style: AppType.h3(color: AppColors.ink800)
                                    .copyWith(fontSize: 13)),
                          ),
                          title: Text(p.name,
                              style:
                                  AppType.h3().copyWith(fontSize: 14)),
                          subtitle: Text(
                              [
                                if (p.phone.isNotEmpty) p.phone,
                                if (p.note.isNotEmpty) p.note,
                                'tap for ledger & aging',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall()
                                  .copyWith(fontSize: 11)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.end,
                                mainAxisAlignment:
                                    MainAxisAlignment.center,
                                children: [
                                  Text(_rs(bal),
                                      style: AppType.h3().copyWith(
                                          fontSize: 15,
                                          color: bal > 0
                                              ? (p.isCustomer
                                                  ? AppColors.success
                                                  : AppColors.error)
                                              : AppColors
                                                  .textTertiary)),
                                  Text(
                                      p.isCustomer
                                          ? 'owes us'
                                          : 'we owe',
                                      style: AppType.bodySmall()
                                          .copyWith(fontSize: 10)),
                                ],
                              ),
                              IconButton(
                                iconSize: 16,
                                onPressed: () => showPartyDialog(
                                    context, ref, p,
                                    forceType: p.type),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                            ],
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
  Future<void> _exportParties({required bool csv}) async {
    final parties = ref.read(partiesProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final shown =
        parties.where((p) => p.type == _type && p.enabled).toList();
    const headers = ['name', 'phone', 'note', 'openingPkr', 'balance'];
    final rows = [
      for (final p in shown)
        [
          p.name, p.phone, p.note, '${p.openingPkr}',
          '${partyBalance(p, txns)}' //
        ]
    ];
    final label = _type == 'customer' ? 'Customers' : 'Vendors';
    if (csv) {
      await exportCsv(
          'mavensfly-${label.toLowerCase()}.csv', headers, rows);
    } else {
      await exportPdf(label, headers, rows);
    }
  }

  Future<void> _importParties(BuildContext context) async {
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

    final parties = <Party>[
      for (final row in rows.skip(1))
        if (cell(row, 'name').isNotEmpty)
          Party(
            name: cell(row, 'name'),
            type: _type,
            phone: cell(row, 'phone'),
            note: cell(row, 'note'),
            openingPkr: int.tryParse(
                    cell(row, 'openingPkr').replaceAll(',', '')) ??
                0,
          ),
    ];
    if (parties.isEmpty || !context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
            'Import ${_type == 'customer' ? 'customers' : 'vendors'}?'),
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
    for (final p in parties) {
      await repo.saveDoc('parties', null, p.toMap(),
          logAs: '${p.type} "${p.name}" imported');
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${parties.length} imported.')));
    }
  }
}

/// Add/edit a customer or vendor.
void showPartyDialog(BuildContext context, WidgetRef ref, Party? existing,
    {required String forceType}) {
  final name = TextEditingController(text: existing?.name);
  final phone = TextEditingController(text: existing?.phone);
  final note = TextEditingController(text: existing?.note);
  final opening =
      TextEditingController(text: '${existing?.openingPkr ?? 0}');
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(existing == null
          ? (forceType == 'customer' ? 'New Customer' : 'New Vendor')
          : 'Edit ${existing.name}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: name,
                decoration: InputDecoration(
                    labelText: forceType == 'customer'
                        ? 'Customer name *'
                        : 'Vendor name (airline / hotel supplier / '
                            'operator) *')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: phone,
                decoration:
                    const InputDecoration(labelText: 'Phone / contact')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: note,
                decoration: const InputDecoration(
                    labelText: 'Note (e.g. IATA / PIA GSA / Makkah '
                        'hotels)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: opening,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: forceType == 'customer'
                        ? 'Opening balance they owe (PKR)'
                        : 'Opening balance we owe (PKR)',
                    prefixText: 'Rs ')),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () async {
            if (name.text.trim().isEmpty) return;
            await ref.read(adminRepoProvider).saveDoc(
                'parties',
                existing?.id,
                Party(
                  name: name.text.trim(),
                  type: forceType,
                  phone: phone.text.trim(),
                  note: note.text.trim(),
                  openingPkr: int.tryParse(
                          opening.text.replaceAll(',', '').trim()) ??
                      0,
                  enabled: existing?.enabled ?? true,
                ).toMap(),
                logAs: '$forceType "${name.text.trim()}"');
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

/// Full ledger statement of one party with running balance + aging.
class _PartyStatementDialog extends ConsumerWidget {
  const _PartyStatementDialog({required this.party});

  final Party party;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    final mine = txns
        .where((t) => !t.voided && t.partyId == party.id)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final aging = partyAging(party, txns, DateTime.now());
    final balance = partyBalance(party, txns);

    var running = party.openingPkr;
    final rows = <List<String>>[
      if (party.openingPkr != 0)
        ['—', 'Opening balance', '', _n.format(party.openingPkr)],
    ];
    for (final t in mine) {
      final signed = party.isCustomer
          ? (t.voucher == VoucherType.sale
              ? t.amountPkr
              : t.voucher == VoucherType.receipt
                  ? -t.amountPkr
                  : 0)
          : (t.voucher == VoucherType.bill
              ? t.amountPkr
              : t.voucher == VoucherType.payment
                  ? -t.amountPkr
                  : 0);
      running += signed;
      rows.add([
        _d(t.date),
        '${t.voucher.label}${t.description.isEmpty ? '' : ' — ${t.description}'}',
        signed >= 0 ? '+${_n.format(signed)}' : _n.format(signed),
        _n.format(running),
      ]);
    }

    return AlertDialog(
      title: Row(children: [
        Expanded(child: Text('${party.name} — Ledger')),
        Text(_rs(balance),
            style: AppType.h3(
                color: balance > 0
                    ? (party.isCustomer
                        ? AppColors.success
                        : AppColors.error)
                    : AppColors.textTertiary)),
      ]),
      content: SizedBox(
        width: 620,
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
                        ? AppColors.error.withValues(alpha: .07)
                        : AppColors.mist,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                        color: value > 0
                            ? AppColors.error.withValues(alpha: .4)
                            : AppColors.line),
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
          onPressed: () => exportCsv(
              'ledger-${party.name.toLowerCase().replaceAll(' ', '-')}.csv',
              const ['Date', 'Voucher', 'Amount', 'Balance'],
              rows),
          icon: const Icon(Icons.grid_on_outlined, size: 16),
          label: const Text('CSV'),
        ),
        TextButton.icon(
          onPressed: () => exportPdf('Ledger — ${party.name}',
              const ['Date', 'Voucher', 'Amount', 'Balance'], rows),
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

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(bookingFilesProvider).value ?? const [];
    final shown = _status == 'all'
        ? files
        : files.where((f) => f.status == _status).toList();
    final sell = shown.fold(0, (s, f) => s + f.sellPkr);
    final cost = shown.fold(0, (s, f) => s + f.totalCost);

    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        children: [
          Row(children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'all', label: Text('All')),
                ButtonSegment(value: 'open', label: Text('Open')),
                ButtonSegment(value: 'closed', label: Text('Closed')),
              ],
              selected: {_status},
              onSelectionChanged: (s) =>
                  setState(() => _status = s.first),
            ),
            const Spacer(),
            Text(
                'Sell ${_rs(sell)} · Cost ${_rs(cost)} · '
                'Margin ${_rs(sell - cost)}',
                style: AppType.bodySmall(color: AppColors.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(width: AppSpace.md),
            FilledButton.icon(
              onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const _FileDialog(existing: null)),
              icon: const Icon(Icons.create_new_folder_outlined,
                  size: 18),
              label: const Text('New File'),
            ),
          ]),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text(
                        'File costing: one file per booking with the '
                        'sell price and every vendor cost — so each '
                        'Umrah group, ticket or tour shows its true '
                        'profit.',
                        textAlign: TextAlign.center,
                        style: AppType.bodySmall()))
                : ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final f = shown[i];
                      final margin = f.profit;
                      return Card(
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
                                  ? AppColors.ink500
                                      .withValues(alpha: .08)
                                  : AppColors.mist,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(f.fileNo,
                                style: AppType.eyebrow(
                                        color: AppColors.ink700)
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
                              Text('Margin ${_rs(margin)}',
                                  style: AppType.h3().copyWith(
                                      fontSize: 14,
                                      color: margin >= 0
                                          ? AppColors.success
                                          : AppColors.error)),
                              Text(
                                  'Sell ${_rs(f.sellPkr)} · '
                                  'Cost ${_rs(f.totalCost)}',
                                  style: AppType.bodySmall()
                                      .copyWith(fontSize: 10.5)),
                            ],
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

  int get _sellVal =>
      int.tryParse(_sell.text.replaceAll(',', '').trim()) ?? 0;
  int get _costVal => _costs.fold(
      0,
      (s, c) =>
          s + (int.tryParse(c.$3.text.replaceAll(',', '').trim()) ?? 0));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(children: [
        Expanded(
            child: Text(widget.existing == null
                ? 'New Booking File'
                : 'File ${widget.existing!.fileNo}')),
        Text('Margin ${_rs(_sellVal - _costVal)}',
            style: AppType.h3(
                color: _sellVal - _costVal >= 0
                    ? AppColors.success
                    : AppColors.error)),
      ]),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: TextField(
                      controller: _customer,
                      decoration: const InputDecoration(
                          labelText: 'Customer / group name *')),
                ),
                const SizedBox(width: AppSpace.sm),
                SizedBox(
                  width: 160,
                  child: TextField(
                      controller: _phone,
                      decoration:
                          const InputDecoration(labelText: 'Phone')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                Expanded(
                  child: TextField(
                      controller: _package,
                      decoration: const InputDecoration(
                          labelText:
                              'Package / service (e.g. 15-day Umrah)')),
                ),
                const SizedBox(width: AppSpace.sm),
                SizedBox(
                  width: 160,
                  child: DropdownButtonFormField<String>(
                    initialValue: _dept,
                    decoration:
                        const InputDecoration(labelText: 'Dept'),
                    items: [
                      for (final d in _depts)
                        DropdownMenuItem(
                            value: d,
                            child: Text(Department.byId(d).label,
                                overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) =>
                        setState(() => _dept = v ?? 'umrah'),
                  ),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                Expanded(
                  child: TextField(
                      controller: _sell,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Sell price (PKR) *',
                          prefixText: 'Rs ')),
                ),
                const SizedBox(width: AppSpace.sm),
                SizedBox(
                  width: 160,
                  child: DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration:
                        const InputDecoration(labelText: 'Status'),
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
              ]),
              const SizedBox(height: AppSpace.lg),
              Row(children: [
                Text('VENDOR COSTS',
                    style: AppType.eyebrow(color: AppColors.gold600)),
                const Spacer(),
                Text('Total ${_rs(_costVal)}',
                    style: AppType.bodySmall()
                        .copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(width: AppSpace.sm),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _costs.add((
                        TextEditingController(),
                        TextEditingController(),
                        TextEditingController(),
                      ))),
                  icon: const Icon(Icons.add, size: 14),
                  label: const Text('Add cost'),
                ),
              ]),
              const SizedBox(height: AppSpace.sm),
              for (var i = 0; i < _costs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  child: Row(children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                          controller: _costs[i].$1,
                          decoration: const InputDecoration(
                              hintText: 'Cost item (visa / hotel / '
                                  'ticket / transport)',
                              isDense: true)),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      flex: 2,
                      child: TextField(
                          controller: _costs[i].$2,
                          decoration: const InputDecoration(
                              hintText: 'Vendor', isDense: true)),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    SizedBox(
                      width: 110,
                      child: TextField(
                          controller: _costs[i].$3,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                              hintText: 'PKR', isDense: true)),
                    ),
                    IconButton(
                      iconSize: 16,
                      onPressed: () =>
                          setState(() => _costs.removeAt(i)),
                      icon: const Icon(Icons.close),
                    ),
                  ]),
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
      actions: [
        if (widget.existing != null)
          TextButton(
            onPressed: () async {
              await ref.read(adminRepoProvider).deleteDoc(
                  'bookingFiles', widget.existing!.id,
                  logAs: 'File ${widget.existing!.fileNo} deleted');
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Delete',
                style: TextStyle(color: AppColors.error)),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save File'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (_customer.text.trim().isEmpty) return;
    setState(() => _saving = true);
    final now = DateTime.now();
    final fileNo = widget.existing?.fileNo ??
        'MF-FILE-${now.year % 100}'
            '${now.month.toString().padLeft(2, '0')}-'
            '${(now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0')}';
    final file = BookingFile(
      fileNo: fileNo,
      customerName: _customer.text.trim(),
      phone: _phone.text.trim(),
      dept: _dept,
      packageTitle: _package.text.trim(),
      sellPkr: _sellVal,
      costs: [
        for (final (desc, vendor, amount) in _costs)
          if (desc.text.trim().isNotEmpty ||
              (int.tryParse(amount.text.trim()) ?? 0) != 0)
            CostLine(
              description: desc.text.trim(),
              vendor: vendor.text.trim(),
              amountPkr: int.tryParse(
                      amount.text.replaceAll(',', '').trim()) ??
                  0,
            ),
      ],
      status: _status,
      notes: _notes.text.trim(),
      createdAt: widget.existing?.createdAt,
    );
    try {
      await ref.read(adminRepoProvider).saveDoc(
          'bookingFiles', widget.existing?.id, file.toMap(),
          logAs: 'Booking file $fileNo');
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// ---------------------------------------------------------------------------
// Chart of accounts
// ---------------------------------------------------------------------------

class _AccountsTab extends ConsumerWidget {
  const _AccountsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(finAccountsProvider).value ?? const [];
    final txns = ref.watch(finTxnsProvider).value ?? const [];

    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        children: [
          Row(children: [
            Text('Chart of Accounts', style: AppType.h3()),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => _showAccountDialog(context, ref, null),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New Account'),
            ),
          ]),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: ListView(
              children: [
                for (final type in AccountType.values) ...[
                  Padding(
                    padding: const EdgeInsets.only(
                        top: AppSpace.md, bottom: AppSpace.sm),
                    child: Text(type.label.toUpperCase(),
                        style: AppType.eyebrow(
                            color: AppColors.gold600)),
                  ),
                  for (final a in accounts
                      .where((a) => a.type == type && a.enabled))
                    Card(
                      child: ListTile(
                        dense: true,
                        onTap: () => showDialog<void>(
                            context: context,
                            builder: (_) =>
                                _LedgerDialog(account: a)),
                        title: Text(a.name,
                            style:
                                AppType.h3().copyWith(fontSize: 14)),
                        subtitle: Text(
                            [
                              if (a.group.isNotEmpty) a.group,
                              if (a.isCash) 'cash/bank',
                              'tap for ledger',
                            ].join(' · '),
                            style: AppType.bodySmall()
                                .copyWith(fontSize: 11)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_rs(accountDisplayBalance(a, txns)),
                                style: AppType.h3()
                                    .copyWith(fontSize: 14.5)),
                            IconButton(
                              iconSize: 16,
                              onPressed: () =>
                                  _showAccountDialog(context, ref, a),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                          ],
                        ),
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

  void _showAccountDialog(
      BuildContext context, WidgetRef ref, FinAccount? existing) {
    final name = TextEditingController(text: existing?.name);
    final group = TextEditingController(text: existing?.group);
    final opening =
        TextEditingController(text: '${existing?.openingPkr ?? 0}');
    var type = existing?.type ?? AccountType.expense;
    var isCash = existing?.isCash ?? false;
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title:
              Text(existing == null ? 'New Account' : 'Edit Account'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(
                        labelText: 'Account name *')),
                const SizedBox(height: AppSpace.md),
                DropdownButtonFormField<AccountType>(
                  initialValue: type,
                  decoration:
                      const InputDecoration(labelText: 'Type'),
                  items: [
                    for (final t in AccountType.values)
                      DropdownMenuItem(
                          value: t, child: Text(t.label)),
                  ],
                  onChanged: (v) => setDialogState(
                      () => type = v ?? AccountType.expense),
                ),
                const SizedBox(height: AppSpace.md),
                TextField(
                    controller: group,
                    decoration: const InputDecoration(
                        labelText:
                            'Group (Sales / Cost of Sales / Operating '
                            'Expenses…)')),
                const SizedBox(height: AppSpace.md),
                TextField(
                    controller: opening,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Opening balance (PKR)',
                        prefixText: 'Rs ')),
                const SizedBox(height: AppSpace.sm),
                Row(children: [
                  Expanded(
                      child: Text('Cash or bank account',
                          style: AppType.bodySmall())),
                  Switch(
                    value: isCash,
                    activeThumbColor: AppColors.gold600,
                    onChanged: (v) =>
                        setDialogState(() => isCash = v),
                  ),
                ]),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty) return;
                await ref.read(adminRepoProvider).saveDoc(
                    'finAccounts',
                    existing?.id,
                    FinAccount(
                      name: name.text.trim(),
                      type: type,
                      group: group.text.trim(),
                      openingPkr: int.tryParse(opening.text
                              .replaceAll(',', '')
                              .trim()) ??
                          0,
                      isCash: isCash,
                      order: existing?.order ?? 99,
                      enabled: existing?.enabled ?? true,
                    ).toMap(),
                    logAs: 'Account "${name.text.trim()}"');
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ledger of one account: every voucher touching it, running balance.
class _LedgerDialog extends ConsumerWidget {
  const _LedgerDialog({required this.account});

  final FinAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    final mine = txns
        .where((t) =>
            !t.voided &&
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
    for (final t in mine) {
      final isDebit = t.debitAccountId == account.id;
      final natural = switch (account.type) {
        AccountType.asset || AccountType.expense =>
          isDebit ? t.amountPkr : -t.amountPkr,
        _ => isDebit ? -t.amountPkr : t.amountPkr,
      };
      running += natural;
      rows.add([
        _d(t.date),
        '${t.voucher.label}'
            '${t.description.isEmpty ? '' : ' — ${t.description}'}',
        isDebit ? _n.format(t.amountPkr) : '',
        isDebit ? '' : _n.format(t.amountPkr),
        _n.format(running),
      ]);
    }
    const headers = ['Date', 'Voucher', 'Debit', 'Credit', 'Balance'];

    return AlertDialog(
      title: Row(children: [
        Expanded(child: Text('${account.name} — Ledger')),
        Text(_rs(accountDisplayBalance(account, txns)),
            style: AppType.h3()),
      ]),
      content: SizedBox(
        width: 640,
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
          onPressed: () => exportCsv(
              'ledger-${account.name.toLowerCase().replaceAll(' ', '-')}.csv',
              headers,
              rows),
          icon: const Icon(Icons.grid_on_outlined, size: 16),
          label: const Text('CSV'),
        ),
        TextButton.icon(
          onPressed: () =>
              exportPdf('Ledger — ${account.name}', headers, rows),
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
    final reports = <(IconData, String, String, VoidCallback)>[
      (
        Icons.balance_outlined,
        'Trial Balance',
        'Every account with its net debit/credit — must always balance.',
        () => _trialBalance(context, ref)
      ),
      (
        Icons.assessment_outlined,
        'Profit & Loss',
        'Income vs cost of sales vs expenses for any period.',
        () => _pnl(context, ref)
      ),
      (
        Icons.menu_book_outlined,
        'Cash Book',
        'Every rupee in and out of cash & bank accounts, day by day.',
        () => _cashBook(context, ref)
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
        Icons.donut_small_outlined,
        'Sales by Department',
        'Umrah, tours, visas, ticketing, hotels, transport — any period.',
        () => _deptSales(context, ref)
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.md,
        children: [
          for (final (icon, title, detail, onTap) in reports)
            SizedBox(
              width: 320,
              child: Card(
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, color: AppColors.gold600, size: 26),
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
                              Text(detail, style: AppType.bodySmall()),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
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
    final totalDr = rowsData.fold(0, (s, r) => s + r.debit);
    final totalCr = rowsData.fold(0, (s, r) => s + r.credit);
    final rows = [
      for (final r in rowsData)
        [
          r.account.name,
          r.account.type.label,
          r.debit == 0 ? '' : _n.format(r.debit),
          r.credit == 0 ? '' : _n.format(r.credit),
        ],
      ['TOTAL', '', _n.format(totalDr), _n.format(totalCr)],
    ];
    _showReport(context, 'Trial Balance',
        const ['Account', 'Type', 'Debit', 'Credit'], rows,
        note: totalDr == totalCr
            ? 'Balanced ✓ (Dr ${_rs(totalDr)} = Cr ${_rs(totalCr)})'
            : 'OUT OF BALANCE — check opening balances');
  }

  Future<void> _pnl(BuildContext context, WidgetRef ref) async {
    final range = await _pickRange(context);
    if (range == null || !context.mounted) return;
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final pnl = profitAndLoss(accounts, txns, range.$1, range.$2);
    final cos = pnl.expenses.entries
        .where((e) => e.key.group == 'Cost of Sales')
        .toList();
    final opex = pnl.expenses.entries
        .where((e) => e.key.group != 'Cost of Sales')
        .toList();
    final cosTotal = cos.fold(0, (s, e) => s + e.value);
    final grossProfit = pnl.totalIncome - cosTotal;
    final rows = <List<String>>[
      ['INCOME', ''],
      for (final e in pnl.income.entries)
        ['  ${e.key.name}', _n.format(e.value)],
      ['Total Income', _n.format(pnl.totalIncome)],
      ['COST OF SALES', ''],
      for (final e in cos) ['  ${e.key.name}', _n.format(e.value)],
      ['Gross Profit', _n.format(grossProfit)],
      ['OPERATING EXPENSES', ''],
      for (final e in opex) ['  ${e.key.name}', _n.format(e.value)],
      ['NET PROFIT', _n.format(pnl.netProfit)],
    ];
    _showReport(
        context,
        'Profit & Loss (${_d(range.$1)} → ${_d(range.$2)})',
        const ['', 'PKR'],
        rows,
        note: 'Net profit: ${_rs(pnl.netProfit)}');
  }

  Future<void> _cashBook(BuildContext context, WidgetRef ref) async {
    final range = await _pickRange(context);
    if (range == null || !context.mounted) return;
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final book = cashBook(accounts, txns, range.$1, range.$2);
    final inflow =
        book.where((r) => r.signed > 0).fold(0, (s, r) => s + r.signed);
    final outflow =
        book.where((r) => r.signed < 0).fold(0, (s, r) => s - r.signed);
    final rows = [
      for (final r in book)
        [
          _d(r.txn.date),
          r.account.name,
          '${r.txn.voucher.label}'
              '${r.txn.description.isEmpty ? '' : ' — ${r.txn.description}'}',
          r.signed > 0 ? _n.format(r.signed) : '',
          r.signed < 0 ? _n.format(-r.signed) : '',
        ],
      ['TOTAL', '', '', _n.format(inflow), _n.format(outflow)],
    ];
    _showReport(
        context,
        'Cash Book (${_d(range.$1)} → ${_d(range.$2)})',
        const ['Date', 'Account', 'Voucher', 'In', 'Out'],
        rows,
        note: 'Net cash movement: ${_rs(inflow - outflow)}');
  }

  void _aging(BuildContext context, WidgetRef ref,
      {required bool customers}) {
    final parties = ref.read(partiesProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final now = DateTime.now();
    final shown = parties
        .where((p) => p.enabled && p.isCustomer == customers)
        .toList();
    final totals = [0, 0, 0, 0];
    final rows = <List<String>>[];
    for (final p in shown) {
      final aging = partyAging(p, txns, now);
      final total = aging.fold(0, (a, b) => a + b);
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
      _n.format(totals.fold(0, (a, b) => a + b)),
    ]);
    _showReport(
        context,
        customers ? 'Receivables Aging' : 'Payables Aging',
        const ['Party', '0–30', '31–60', '61–90', '90+', 'Total'],
        rows);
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
    final total = sales.fold(0, (s, e) => s + e.value);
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
        'Sales by Department (${_d(range.$1)} → ${_d(range.$2)})',
        const ['Department', 'Sales PKR', 'Share'],
        rows);
  }

  void _showReport(BuildContext context, String title,
      List<String> headers, List<List<String>> rows,
      {String? note}) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 640,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (note != null) ...[
                Text(note,
                    style: AppType.bodySmall(color: AppColors.ink700)
                        .copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpace.sm),
              ],
              Flexible(child: _ReportTable(headers: headers, rows: rows)),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => exportCsv(
                '${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}.csv',
                headers,
                rows),
            icon: const Icon(Icons.grid_on_outlined, size: 16),
            label: const Text('CSV'),
          ),
          TextButton.icon(
            onPressed: () => exportPdf(title, headers, rows),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('PDF'),
          ),
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }
}

/// Compact scrollable report table used across statements and reports.
class _ReportTable extends StatelessWidget {
  const _ReportTable({required this.headers, required this.rows});

  final List<String> headers;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Table(
        border: TableBorder(
          horizontalInside:
              BorderSide(color: AppColors.line.withValues(alpha: .7)),
        ),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: const BoxDecoration(color: AppColors.ink800),
            children: [
              for (final h in headers)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 7),
                  child: Text(h,
                      style: AppType.eyebrow(color: Colors.white)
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
                    child: Text(i < row.length ? row[i] : '',
                        style: AppType.bodySmall(
                                color: AppColors.textPrimary)
                            .copyWith(fontSize: 12)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
