/// General Ledger: every posted accounting entry of the company, one
/// line per debit and per credit, read straight from the ledger
/// (`finTxns`). Pick one account for its own ledger with opening,
/// running and closing balance; or look across all accounts, where
/// total debits always equal total credits. A statement is a party's
/// view; this is the books' view.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/models/finance_models.dart';
import 'widgets/admin_ui.dart';

/// One side of one entry.
class LedgerLine {
  const LedgerLine(this.txn, this.accountId, this.debit, this.credit,
      this.balance);
  final FinTxn txn;
  final String accountId;
  final int debit, credit;

  /// Running balance in the account's normal direction; null when
  /// several accounts are shown together.
  final int? balance;
}

bool _debitNormal(AccountType t) =>
    t == AccountType.asset || t == AccountType.expense;

String _statusOf(FinTxn t) =>
    t.voided ? 'Voided' : t.approved ? 'Posted' : 'Awaiting approval';

/// The ledger lines for a filter. Pure, so the figures are testable.
({List<LedgerLine> lines, int opening, int debit, int credit, int? closing})
    buildLedger({
  required List<FinTxn> txns,
  required Map<String, FinAccount> accounts,
  String accountId = '',
  AccountType? type,
  DateTime? from,
  DateTime? to,
  String query = '',
  VoucherType? voucher,
  String status = 'Posted',
  Map<String, String> partyNames = const {},
}) {
  final single = accountId.isNotEmpty ? accounts[accountId] : null;
  final sign = single != null && !_debitNormal(single.type) ? -1 : 1;
  bool wanted(String id) =>
      accountId.isNotEmpty ? id == accountId : type == null || accounts[id]?.type == type;
  final q = query.trim().toLowerCase();
  bool matches(FinTxn t) =>
      q.isEmpty ||
      [
        t.refNo,
        t.description,
        t.id,
        t.invoiceId ?? '',
        partyNames[t.partyId] ?? '',
        accounts[t.debitAccountId]?.name ?? '',
        accounts[t.creditAccountId]?.name ?? '',
        '${t.amountPkr}',
      ].any((v) => v.toLowerCase().contains(q));
  final sorted = [...txns]..sort((a, b) => a.date.compareTo(b.date));
  var opening = single?.openingPkr ?? 0;
  var bal = opening;
  var dr = 0, cr = 0;
  final lines = <LedgerLine>[];
  final end = to?.add(const Duration(days: 1));
  for (final t in sorted) {
    // The balance of an account is what is posted: voided and
    // unapproved entries never move it, whatever is being listed.
    final counts = !t.voided && t.approved;
    final before = from != null && t.date.isBefore(from);
    final after = end != null && !t.date.isBefore(end);
    for (final (id, isDebit) in [
      (t.debitAccountId, true),
      (t.creditAccountId, false)
    ]) {
      if (!wanted(id)) continue;
      final move = (isDebit ? t.amountPkr : -t.amountPkr) * sign;
      if (before) {
        if (counts && single != null) {
          opening += move;
          bal = opening;
        }
        continue;
      }
      if (after) continue;
      if (counts && single != null) bal += move;
      if (_statusOf(t) != status && status != 'All') continue;
      if (voucher != null && t.voucher != voucher) continue;
      if (!matches(t)) continue;
      if (counts) {
        if (isDebit) {
          dr += t.amountPkr;
        } else {
          cr += t.amountPkr;
        }
      }
      lines.add(LedgerLine(t, id, isDebit ? t.amountPkr : 0,
          isDebit ? 0 : t.amountPkr, single == null ? null : bal));
    }
  }
  return (
    lines: lines,
    opening: opening,
    debit: dr,
    credit: cr,
    closing: single == null ? null : bal
  );
}

class GeneralLedgerScreen extends ConsumerStatefulWidget {
  const GeneralLedgerScreen({super.key});

  @override
  ConsumerState<GeneralLedgerScreen> createState() => _State();
}

class _State extends ConsumerState<GeneralLedgerScreen> {
  String _account = '';
  AccountType? _type;
  VoucherType? _voucher;
  String _status = 'Posted';
  String _query = '';
  DateTimeRange? _range;

  String _d(DateTime d) => d.toIso8601String().substring(0, 10);

  @override
  Widget build(BuildContext context) {
    final txns = ref.watch(finTxnsProvider).value;
    final accountList = ref.watch(finAccountsProvider).value;
    if (txns == null || accountList == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final accounts = {for (final a in accountList) a.id: a};
    final parties = {
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        p.id: p.name,
    };
    final r = buildLedger(
        txns: txns,
        accounts: accounts,
        accountId: _account,
        type: _type,
        from: _range?.start,
        to: _range?.end,
        query: _query,
        voucher: _voucher,
        status: _status,
        partyNames: parties);
    final single = accounts[_account];
    Widget stat(String label, String value, {bool strong = false, Color? c}) =>
        Padding(
          padding: const EdgeInsets.only(right: AppSpace.lg),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label.toUpperCase(),
                    style: AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontSize: 10.5, letterSpacing: 0.6)),
                Text(value,
                    style: AppType.body().copyWith(
                        color: c ?? cc.textPrimary,
                        fontWeight:
                            strong ? FontWeight.w800 : FontWeight.w600)),
              ]),
        );
    Widget cell(double w, String s,
            {bool right = false, bool bold = false, Color? color}) =>
        SizedBox(
          width: w,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(s,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: right ? TextAlign.right : TextAlign.left,
                style: AppType.bodySmall(color: color ?? cc.textPrimary)
                    .copyWith(
                        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                        fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        );
    const w = <double>[92, 110, 150, 190, 150, 260, 110, 110, 120, 120];
    final total = w.fold<double>(0, (a, b) => a + b);
    final heads = [
      'Date', 'Entry type', 'Reference', 'Account', 'Party', //
      'Description', 'Debit', 'Credit', 'Balance', 'Status'
    ];
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'General Ledger',
            subtitle: 'Every posted entry, a line per debit and per credit. '
                'Choose an account for its own ledger with opening and '
                'running balance.',
            actions: [
              OutlinedButton.icon(
                key: const ValueKey('gl-export'),
                icon: const Icon(Icons.table_view_outlined, size: 18),
                label: const Text('Excel'),
                onPressed: r.lines.isEmpty
                    ? null
                    : () => exportSheet(
                          'general-ledger${single == null ? '' : '-${single.name}'}',
                          heads,
                          [
                            for (final l in r.lines)
                              [
                                _d(l.txn.date),
                                l.txn.voucher.label,
                                l.txn.refNo,
                                accounts[l.accountId]?.name ?? l.accountId,
                                parties[l.txn.partyId] ?? '',
                                l.txn.description,
                                '${l.debit}',
                                '${l.credit}',
                                '${l.balance ?? ''}',
                                _statusOf(l.txn),
                              ],
                          ],
                          title: 'General Ledger'
                              '${single == null ? '' : ': ${single.name}'}'),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownMenu<String>(
                key: const ValueKey('gl-account'),
                width: 280,
                enableFilter: true,
                requestFocusOnTap: true,
                label: const Text('Account'),
                initialSelection: _account,
                onSelected: (v) => setState(() => _account = v ?? ''),
                dropdownMenuEntries: [
                  const DropdownMenuEntry(value: '', label: 'All accounts'),
                  for (final a in accountList)
                    DropdownMenuEntry(
                        value: a.id, label: '${a.name} (${a.type.label})'),
                ],
              ),
              if (_account.isEmpty)
                DropdownMenu<AccountType?>(
                  key: const ValueKey('gl-type'),
                  width: 170,
                  label: const Text('Ledger'),
                  initialSelection: _type,
                  onSelected: (v) => setState(() => _type = v),
                  dropdownMenuEntries: [
                    const DropdownMenuEntry(value: null, label: 'All ledgers'),
                    for (final t in AccountType.values)
                      DropdownMenuEntry(value: t, label: '${t.label} ledger'),
                  ],
                ),
              DropdownMenu<VoucherType?>(
                key: const ValueKey('gl-voucher'),
                width: 190,
                label: const Text('Entry type'),
                initialSelection: _voucher,
                onSelected: (v) => setState(() => _voucher = v),
                dropdownMenuEntries: [
                  const DropdownMenuEntry(value: null, label: 'All entries'),
                  for (final t in VoucherType.values)
                    DropdownMenuEntry(value: t, label: t.label),
                ],
              ),
              DropdownMenu<String>(
                key: const ValueKey('gl-status'),
                width: 190,
                label: const Text('Posting status'),
                initialSelection: _status,
                onSelected: (v) => setState(() => _status = v ?? 'Posted'),
                dropdownMenuEntries: const [
                  DropdownMenuEntry(value: 'Posted', label: 'Posted'),
                  DropdownMenuEntry(
                      value: 'Awaiting approval', label: 'Awaiting approval'),
                  DropdownMenuEntry(value: 'Voided', label: 'Voided'),
                  DropdownMenuEntry(value: 'All', label: 'All'),
                ],
              ),
              OutlinedButton.icon(
                key: const ValueKey('gl-dates'),
                icon: const Icon(Icons.date_range_outlined, size: 18),
                label: Text(_range == null
                    ? 'All dates'
                    : '${_d(_range!.start)} to ${_d(_range!.end)}'),
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(now.year + 1, 12, 31),
                      initialDateRange: _range);
                  if (picked != null) setState(() => _range = picked);
                },
              ),
              if (_range != null)
                IconButton(
                    tooltip: 'All dates',
                    onPressed: () => setState(() => _range = null),
                    icon: const Icon(Icons.close, size: 18)),
              SizedBox(
                width: 300,
                child: TextField(
                  key: const ValueKey('gl-search'),
                  decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(Icons.search, size: 18),
                      hintText:
                          'Reference, invoice, party, description, amount'),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: AdminPanel(
              padding: EdgeInsets.zero,
              child: Scrollbar(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: total,
                    child: Column(children: [
                      Container(
                        height: 38,
                        color: cc.mist,
                        child: Row(children: [
                          for (final (i, h) in heads.indexed)
                            cell(w[i], h,
                                bold: true,
                                right: i >= 6 && i <= 8,
                                color: cc.textSecondary),
                        ]),
                      ),
                      if (single != null)
                        Container(
                          height: 34,
                          decoration: BoxDecoration(
                              border: Border(
                                  bottom: BorderSide(color: cc.line))),
                          child: Row(children: [
                            cell(w[0] + w[1] + w[2] + w[3] + w[4] + w[5],
                                'Opening balance',
                                bold: true),
                            cell(w[6], ''),
                            cell(w[7], ''),
                            cell(w[8], formatPkrPlain(r.opening),
                                right: true, bold: true),
                          ]),
                        ),
                      Expanded(
                        child: r.lines.isEmpty
                            ? Center(
                                child: Text('No entries for this filter.',
                                    key: const ValueKey('gl-empty'),
                                    style: AppType.bodySmall(
                                        color: cc.textSecondary)))
                            : ListView.builder(
                                itemExtent: 36,
                                itemCount: r.lines.length,
                                itemBuilder: (context, i) {
                                  final l = r.lines[i];
                                  final t = l.txn;
                                  return InkWell(
                                    key: ValueKey('gl-row-$i'),
                                    onTap: () => _detail(t, accounts, parties),
                                    child: Container(
                                      decoration: BoxDecoration(
                                          border: Border(
                                              bottom: BorderSide(
                                                  color: cc.line))),
                                      child: Row(children: [
                                        cell(w[0], _d(t.date)),
                                        cell(w[1], t.voucher.label),
                                        cell(w[2], t.refNo),
                                        cell(
                                            w[3],
                                            accounts[l.accountId]?.name ??
                                                l.accountId),
                                        cell(w[4], parties[t.partyId] ?? ''),
                                        cell(w[5], t.description),
                                        cell(
                                            w[6],
                                            l.debit == 0
                                                ? ''
                                                : formatPkrPlain(l.debit),
                                            right: true),
                                        cell(
                                            w[7],
                                            l.credit == 0
                                                ? ''
                                                : formatPkrPlain(l.credit),
                                            right: true),
                                        cell(
                                            w[8],
                                            l.balance == null
                                                ? ''
                                                : formatPkrPlain(l.balance!),
                                            right: true,
                                            bold: true),
                                        cell(w[9], _statusOf(t),
                                            color: t.voided
                                                ? cc.error
                                                : t.approved
                                                    ? cc.success
                                                    : cc.warning),
                                      ]),
                                    ),
                                  );
                                }),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Row(children: [
            stat('Entries', '${r.lines.length}'),
            if (single != null)
              stat('Opening', moneyPkr(r.opening)),
            stat('Total debits', moneyPkr(r.debit)),
            stat('Total credits', moneyPkr(r.credit)),
            if (single != null)
              stat('Closing balance', moneyPkr(r.closing), strong: true)
            else if (_type == null && _voucher == null && _query.isEmpty)
              stat(
                  'Difference',
                  moneyPkr(r.debit - r.credit),
                  strong: true,
                  c: r.debit == r.credit ? cc.success : cc.error),
          ]),
        ],
      ),
    );
  }

  void _detail(FinTxn t, Map<String, FinAccount> accounts,
          Map<String, String> parties) =>
      showDialog<void>(
          context: context,
          builder: (context) {
            Widget row(String l, String v) => v.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                              width: 150,
                              child: Text(l,
                                  style: AppType.bodySmall(
                                      color: cc.textSecondary))),
                          Expanded(
                              child: SelectableText(v,
                                  style: AppType.bodySmall().copyWith(
                                      fontWeight: FontWeight.w600))),
                        ]));
            return AlertDialog(
              title: Text('${t.voucher.label} ${t.refNo}'),
              content: SizedBox(
                width: 520,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      row('Transaction ID', t.id),
                      row('Date', _d(t.date)),
                      row('Status', _statusOf(t)),
                      row('Debit',
                          '${accounts[t.debitAccountId]?.name ?? t.debitAccountId}   ${moneyPkr(t.amountPkr)}'),
                      row('Credit',
                          '${accounts[t.creditAccountId]?.name ?? t.creditAccountId}   ${moneyPkr(t.amountPkr)}'),
                      row(
                          'Currency',
                          t.currency == 'PKR' || t.amountFx == 0
                              ? 'PKR'
                              : '${t.currency} ${t.amountFx} at ${t.fxRate}'),
                      row('Party', parties[t.partyId] ?? ''),
                      row('Department', t.dept ?? ''),
                      row('Invoice', t.invoiceId ?? ''),
                      row('Description', t.description),
                      row('Entered by', t.createdBy),
                      row('Entered at',
                          t.createdAt == null ? '' : '${t.createdAt}'),
                    ]),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close')),
              ],
            );
          });
}

/// `1,234` (no currency word), brackets for a negative.
String formatPkrPlain(int v) {
  final s = moneyPkr(v.abs()).replaceFirst('PKR ', '');
  return v < 0 ? '($s)' : s;
}
