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
import '../../core/utils/export/ledger_pdf.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart' show staffSelfProvider;
import 'widgets/account_picker.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/posting_ui.dart';

/// One side of one entry.
class LedgerLine {
  const LedgerLine(
    this.txn,
    this.accountId,
    this.debit,
    this.credit,
    this.balance,
  );
  final FinTxn txn;
  final String accountId;
  final int debit, credit;

  /// Running balance in the account's normal direction; null when
  /// several accounts are shown together.
  final int? balance;
}

bool _debitNormal(AccountType t) =>
    t == AccountType.asset || t == AccountType.expense;

String _statusOf(FinTxn t) => t.voided
    ? 'Voided'
    : t.approved
    ? 'Posted'
    : 'Awaiting approval';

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
  bool wanted(String id) => accountId.isNotEmpty
      ? id == accountId
      : type == null || accounts[id]?.type == type;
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
      (t.creditAccountId, false),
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
      lines.add(
        LedgerLine(
          t,
          id,
          isDebit ? t.amountPkr : 0,
          isDebit ? 0 : t.amountPkr,
          single == null ? null : bal,
        ),
      );
    }
  }
  return (
    lines: lines,
    opening: opening,
    debit: dr,
    credit: cr,
    closing: single == null ? null : bal,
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
  String _period = 'all';

  String _d(DateTime d) => d.toIso8601String().substring(0, 10);

  void _setPeriod(String id) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _period = id;
      _range = switch (id) {
        'month' => DateTimeRange(
          start: DateTime(now.year, now.month),
          end: today,
        ),
        'last' => DateTimeRange(
          start: DateTime(now.year, now.month - 1),
          end: DateTime(now.year, now.month, 0),
        ),
        'year' => DateTimeRange(start: DateTime(now.year), end: today),
        _ => null,
      };
    });
  }

  static const _cols = [
    LedgerCol('Date', width: 86),
    LedgerCol('Type', width: 128),
    LedgerCol('Reference', width: 176),
    LedgerCol('Account', flex: 5),
    LedgerCol('Party / description', flex: 7),
    LedgerCol('Debit', width: 108, right: true),
    LedgerCol('Credit', width: 108, right: true),
    LedgerCol('Balance', width: 116, right: true),
    LedgerCol('Status', width: 92),
  ];

  /// A narrower desk: the type and status ride under other cells.
  static const _colsCompact = [
    LedgerCol('Date', width: 84),
    LedgerCol('Reference', width: 160),
    LedgerCol('Account / description', flex: 6),
    LedgerCol('Debit', width: 100, right: true),
    LedgerCol('Credit', width: 100, right: true),
    LedgerCol('Balance', width: 108, right: true),
  ];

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
      partyNames: parties,
    );
    final single = accounts[_account];
    final heads = [
      'Date', 'Entry type', 'Reference', 'Account', 'Party', //
      'Description', 'Debit', 'Credit', 'Balance', 'Status',
    ];

    Widget pill(String label, bool on, VoidCallback onTap, {String? id}) =>
        ChoiceChip(
          key: id == null ? null : ValueKey(id),
          label: Text(label),
          selected: on,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          labelStyle: AppType.bodySmall(
            color: on ? cc.onAccent : cc.textSecondary,
          ).copyWith(fontSize: 12, fontWeight: FontWeight.w600),
          selectedColor: cc.ink800,
          backgroundColor: cc.surface,
          side: BorderSide(color: on ? cc.ink800 : cc.line),
          onSelected: (_) => onTap(),
        );

    Widget group(String label, List<Widget> chips) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label.toUpperCase(),
          style: AppType.eyebrow(color: cc.textTertiary).copyWith(fontSize: 10),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: chips),
      ],
    );

    final filters = Container(
      key: const ValueKey('gl-filters'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: 380,
                child: AccountPickerField(
                  key: const ValueKey('gl-account'),
                  accounts: accountList,
                  value: _account,
                  allLabel: 'All accounts',
                  onChanged: (v) => setState(() => _account = v),
                ),
              ),
              SizedBox(
                width: 360,
                child: TextField(
                  key: const ValueKey('gl-search'),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Find an entry',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Reference, party, description, amount',
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<VoucherType?>(
                  key: const ValueKey('gl-voucher'),
                  initialValue: _voucher,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Entry type',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('All entries'),
                    ),
                    for (final t in VoucherType.values)
                      DropdownMenuItem(value: t, child: Text(t.label)),
                  ],
                  onChanged: (v) => setState(() => _voucher = v),
                ),
              ),
              if (_account.isNotEmpty)
                TextButton.icon(
                  key: const ValueKey('gl-clear-account'),
                  onPressed: () => setState(() => _account = ''),
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Show all accounts'),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.lg,
            runSpacing: AppSpace.sm,
            children: [
              group('Period', [
                for (final (id, label) in const [
                  ('all', 'All dates'),
                  ('month', 'This month'),
                  ('last', 'Last month'),
                  ('year', 'This year'),
                ])
                  pill(
                    label,
                    _period == id,
                    () => _setPeriod(id),
                    id: 'gl-period-$id',
                  ),
                pill(
                  _period == 'custom' && _range != null
                      ? '${_d(_range!.start)} to ${_d(_range!.end)}'
                      : 'Custom…',
                  _period == 'custom',
                  () async {
                    final now = DateTime.now();
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(now.year + 1, 12, 31),
                      initialDateRange: _range,
                    );
                    if (picked != null) {
                      setState(() {
                        _range = picked;
                        _period = 'custom';
                      });
                    }
                  },
                  id: 'gl-dates',
                ),
              ]),
              group('Status', [
                for (final s in const [
                  'Posted',
                  'Awaiting approval',
                  'Voided',
                  'All',
                ])
                  pill(
                    s,
                    _status == s,
                    () => setState(() => _status = s),
                    id: 'gl-status-$s',
                  ),
              ]),
              if (_account.isEmpty)
                group('Ledger', [
                  pill(
                    'All',
                    _type == null,
                    () => setState(() => _type = null),
                    id: 'gl-type-all',
                  ),
                  for (final t in AccountType.values)
                    pill(
                      t.label,
                      _type == t,
                      () => setState(() => _type = t),
                      id: 'gl-type-${t.name}',
                    ),
                ]),
            ],
          ),
        ],
      ),
    );

    final balanced = r.debit == r.credit;
    final tiles = single != null
        ? [
            KpiTile(
              'Opening balance',
              moneyPkr(r.opening),
              _range == null
                  ? 'Before the first entry'
                  : 'On ${_d(_range!.start)}',
              Icons.flag_outlined,
              id: 'gl-kpi-opening',
            ),
            KpiTile(
              'Total debits',
              moneyPkr(r.debit),
              '${r.lines.where((l) => l.debit > 0).length} debit lines',
              Icons.south_west,
              color: cc.info,
              id: 'gl-kpi-debit',
            ),
            KpiTile(
              'Total credits',
              moneyPkr(r.credit),
              '${r.lines.where((l) => l.credit > 0).length} credit lines',
              Icons.north_east,
              color: cc.warning,
              id: 'gl-kpi-credit',
            ),
            KpiTile(
              'Closing balance',
              moneyPkr(r.closing),
              '${single.name} · ${single.type.label}',
              Icons.account_balance_wallet_outlined,
              color: (r.closing ?? 0) < 0 ? cc.error : cc.success,
              id: 'gl-kpi-closing',
            ),
          ]
        : [
            KpiTile(
              'Entries',
              '${r.lines.length}',
              'Lines on screen',
              Icons.receipt_long_outlined,
              id: 'gl-kpi-entries',
            ),
            KpiTile(
              'Total debits',
              moneyPkr(r.debit),
              'Posted entries only',
              Icons.south_west,
              color: cc.info,
              id: 'gl-kpi-debit',
            ),
            KpiTile(
              'Total credits',
              moneyPkr(r.credit),
              'Posted entries only',
              Icons.north_east,
              color: cc.warning,
              id: 'gl-kpi-credit',
            ),
            KpiTile(
              'Difference',
              moneyPkr(r.debit - r.credit),
              balanced ? 'The books balance' : 'Filtered view: one side only',
              balanced ? Icons.verified_outlined : Icons.info_outline,
              color: balanced ? cc.success : cc.textSecondary,
              id: 'gl-kpi-difference',
            ),
          ];

    Text small(String v, {Color? c, int lines = 1}) => Text(
      v,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: AppType.bodySmall(
        color: c ?? cc.textSecondary,
      ).copyWith(fontSize: 12.5),
    );

    Widget row(int i, {bool compact = false}) {
      final l = r.lines[i];
      final t = l.txn;
      final party = parties[t.partyId] ?? '';
      if (compact) {
        return LedgerRow(
          key: ValueKey('gl-row-$i'),
          cols: _colsCompact,
          faded: t.voided,
          onTap: () => _detail(t, accounts, parties),
          cells: [
            small(_d(t.date), c: cc.textPrimary),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t.refNo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: moneyStyle(
                    color: cc.textPrimary,
                    size: 12,
                    weight: FontWeight.w500,
                  ),
                ),
                small(
                  '${t.voucher.label}'
                  '${t.voided
                      ? ' · void'
                      : t.approved
                      ? ''
                      : ' · pending'}',
                  c: cc.textTertiary,
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  accounts[l.accountId]?.name ?? l.accountId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body().copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                small(
                  [party, t.description].where((v) => v.isNotEmpty).join(' · '),
                  c: cc.textTertiary,
                ),
              ],
            ),
            Text(
              l.debit == 0 ? '' : formatPkrPlain(l.debit),
              style: moneyStyle(),
            ),
            Text(
              l.credit == 0 ? '' : formatPkrPlain(l.credit),
              style: moneyStyle(),
            ),
            Text(
              l.balance == null ? '' : formatPkrPlain(l.balance!),
              style: moneyStyle(
                weight: FontWeight.w700,
                color: (l.balance ?? 0) < 0 ? cc.error : null,
              ),
            ),
          ],
        );
      }
      return LedgerRow(
        key: ValueKey('gl-row-$i'),
        cols: _cols,
        faded: t.voided,
        onTap: () => _detail(t, accounts, parties),
        cells: [
          small(_d(t.date), c: cc.textPrimary),
          TypeTag(t.voucher.label, cc.textSecondary),
          Text(
            t.refNo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: moneyStyle(
              color: cc.textSecondary,
              size: 12,
              weight: FontWeight.w500,
            ),
          ),
          Text(
            accounts[l.accountId]?.name ?? l.accountId,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.body().copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (party.isNotEmpty) small(party, c: cc.textPrimary),
              if (t.description.isNotEmpty)
                small(
                  t.description,
                  c: party.isEmpty ? cc.textPrimary : cc.textTertiary,
                ),
            ],
          ),
          Text(
            l.debit == 0 ? '' : formatPkrPlain(l.debit),
            style: moneyStyle(),
          ),
          Text(
            l.credit == 0 ? '' : formatPkrPlain(l.credit),
            style: moneyStyle(),
          ),
          Text(
            l.balance == null ? '' : formatPkrPlain(l.balance!),
            style: moneyStyle(
              weight: FontWeight.w700,
              color: (l.balance ?? 0) < 0 ? cc.error : null,
            ),
          ),
          t.voided
              ? const StatusChip.cancelled('VOID')
              : t.approved
              ? const StatusChip.confirmed('POSTED')
              : const StatusChip.followUp('PENDING'),
        ],
      );
    }

    final totals = TotalsBar(
      key: const ValueKey('gl-totals'),
      lead: '${r.lines.length} ${r.lines.length == 1 ? 'line' : 'lines'}',
      items: [
        if (single != null) ('OPENING', moneyPkr(r.opening), null),
        ('TOTAL DEBITS', moneyPkr(r.debit), null),
        ('TOTAL CREDITS', moneyPkr(r.credit), null),
        if (single != null)
          (
            'CLOSING BALANCE',
            moneyPkr(r.closing),
            (r.closing ?? 0) < 0 ? cc.error : cc.success,
          )
        else if (_type == null && _voucher == null && _query.isEmpty)
          (
            'DIFFERENCE',
            moneyPkr(r.debit - r.credit),
            balanced ? cc.success : cc.error,
          ),
      ],
    );

    final empty = Center(
      key: const ValueKey('gl-empty'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: cc.mist, shape: BoxShape.circle),
            child: Icon(
              Icons.menu_book_outlined,
              size: 22,
              color: cc.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'No entries for this filter.',
            style: AppType.h3().copyWith(fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            _status == 'Posted'
                ? 'Try another period, or set Status to All to include '
                      'entries awaiting approval.'
                : 'Try another period, account or search.',
            textAlign: TextAlign.center,
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
          if (_account.isNotEmpty ||
              _type != null ||
              _voucher != null ||
              _range != null ||
              _status != 'Posted') ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('gl-reset'),
              onPressed: () => setState(() {
                _account = '';
                _type = null;
                _voucher = null;
                _range = null;
                _period = 'all';
                _status = 'Posted';
              }),
              icon: const Icon(Icons.restart_alt, size: 16),
              label: const Text('Reset filters'),
            ),
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: single == null
                ? 'General Ledger'
                : 'General Ledger · ${single.name}',
            subtitle:
                'Every posted entry, a line per debit and per credit. '
                'Choose an account for its own ledger with opening and '
                'running balance.',
            actions: [
              PopupMenuButton<String>(
                key: const ValueKey('gl-pdf'),
                tooltip: 'Ledger as a PDF',
                // Always on: an account with no entries still prints its
                // opening and closing balance.
                onSelected: (how) => runPdfGuarded(() async {
                  final bytes = await buildLedgerPdfBytes(
                    accountName: single?.name,
                    accountType: single?.type.label ?? '',
                    accountCode: single?.id ?? '',
                    scope: _type == null
                        ? 'All accounts'
                        : '${_type!.label} ledger',
                    from: _range?.start,
                    to: _range?.end,
                    status: _status,
                    entryType: _voucher?.label ?? 'All entries',
                    search: _query,
                    opening: r.opening,
                    totalDebit: r.debit,
                    totalCredit: r.credit,
                    closing: r.closing,
                    printedBy: ref.read(staffSelfProvider).value?.name ?? '',
                    lines: [
                      for (final l in r.lines)
                        LedgerPdfLine(
                          date: l.txn.date,
                          type: l.txn.voucher.label,
                          ref: l.txn.refNo,
                          account: accounts[l.accountId]?.name ?? l.accountId,
                          party: parties[l.txn.partyId] ?? '',
                          description: l.txn.description,
                          debit: l.debit,
                          credit: l.credit,
                          balance: l.balance,
                          status: _statusOf(l.txn),
                        ),
                    ],
                  );
                  final title =
                      'General Ledger${single == null ? '' : ' ${single.name}'}';
                  if (how == 'open') {
                    await previewPdf(bytes, title);
                  } else if (how == 'print') {
                    await printPdf(bytes, title);
                  } else {
                    await deliverPdf(bytes, title);
                  }
                }, label: 'ledger PDF'),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'save',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.download_outlined, size: 18),
                      title: Text('Download PDF'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'open',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.open_in_new, size: 18),
                      title: Text('Open in a new tab'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'print',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.print_outlined, size: 18),
                      title: Text('Print'),
                    ),
                  ),
                ],
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: cc.ink800,
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 18,
                        color: cc.onAccent,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'PDF',
                        style: AppType.body(
                          color: cc.onAccent,
                        ).copyWith(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      Icon(Icons.arrow_drop_down, size: 18, color: cc.onAccent),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('gl-export'),
                icon: const Icon(Icons.table_view_outlined, size: 18),
                label: const Text('Excel'),
                onPressed: r.lines.isEmpty
                    ? () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Nothing to export: no rows match.')))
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
                        title:
                            'General Ledger'
                            '${single == null ? '' : ': ${single.name}'}',
                      ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final table = box.maxWidth >= 720;
                final compact = box.maxWidth < 1160;
                final tall = box.maxHeight >= 620;
                final panel = Container(
                  key: const ValueKey('gl-table'),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
                  ),
                  child: Column(
                    children: [
                      if (table) LedgerHeader(compact ? _colsCompact : _cols),
                      if (single != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: cc.gold100,
                            border: Border(bottom: BorderSide(color: cc.line)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Opening balance',
                                  style: AppType.bodySmall(
                                    color: cc.textPrimary,
                                  ).copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                formatPkrPlain(r.opening),
                                style: moneyStyle(weight: FontWeight.w700),
                              ),
                              if (table && !compact) const SizedBox(width: 104),
                            ],
                          ),
                        ),
                      Expanded(
                        child: r.lines.isEmpty
                            ? empty
                            : ListView.builder(
                                itemCount: r.lines.length,
                                itemBuilder: (context, i) {
                                  if (table) return row(i, compact: compact);
                                  final l = r.lines[i];
                                  final t = l.txn;
                                  return ListTile(
                                    key: ValueKey('gl-row-$i'),
                                    dense: true,
                                    onTap: () => _detail(t, accounts, parties),
                                    title: Text(
                                      accounts[l.accountId]?.name ??
                                          l.accountId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${_d(t.date)} · ${t.voucher.label} · '
                                      '${t.refNo}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Text(
                                      l.debit > 0
                                          ? 'Dr ${formatPkrPlain(l.debit)}'
                                          : 'Cr ${formatPkrPlain(l.credit)}',
                                      style: moneyStyle(size: 13),
                                    ),
                                  );
                                },
                              ),
                      ),
                      totals,
                    ],
                  ),
                );
                // A short window keeps the table usable: the filters and
                // figures scroll away with it instead of squeezing it.
                if (!tall) {
                  return ListView(
                    children: [
                      filters,
                      const SizedBox(height: AppSpace.sm),
                      KpiStrip(tiles: tiles),
                      const SizedBox(height: AppSpace.sm),
                      SizedBox(height: 460, child: panel),
                    ],
                  );
                }
                return Column(
                  children: [
                    filters,
                    const SizedBox(height: AppSpace.sm),
                    KpiStrip(tiles: tiles),
                    const SizedBox(height: AppSpace.sm),
                    Expanded(child: panel),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _detail(
    FinTxn t,
    Map<String, FinAccount> accounts,
    Map<String, String> parties,
  ) => showDialog<void>(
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
                    child: Text(
                      l,
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      v,
                      style: AppType.bodySmall().copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            );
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
              row(
                'Debit',
                '${accounts[t.debitAccountId]?.name ?? t.debitAccountId}   ${moneyPkr(t.amountPkr)}',
              ),
              row(
                'Credit',
                '${accounts[t.creditAccountId]?.name ?? t.creditAccountId}   ${moneyPkr(t.amountPkr)}',
              ),
              row(
                'Currency',
                t.currency == 'PKR' || t.amountFx == 0
                    ? 'PKR'
                    : '${t.currency} ${t.amountFx} at ${t.fxRate}',
              ),
              row('Party', parties[t.partyId] ?? ''),
              row('Department', t.dept ?? ''),
              row('Invoice', t.invoiceId ?? ''),
              row('Description', t.description),
              row('Entered by', t.createdBy),
              row('Entered at', t.createdAt == null ? '' : '${t.createdAt}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      );
    },
  );
}

/// `1,234` (no currency word), brackets for a negative.
String formatPkrPlain(int v) {
  final s = moneyPkr(v.abs()).replaceFirst('PKR ', '');
  return v < 0 ? '($s)' : s;
}
