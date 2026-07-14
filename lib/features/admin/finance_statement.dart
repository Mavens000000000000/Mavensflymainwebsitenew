import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/statement_pdf.dart';
import '../../data/finance_providers.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';

/// Party account statements — agent (B2B) and customer (B2C), scoped
/// to Visa services by default per the owner's directive. Available to
/// the accounts department and finance sub-users; exports a premium
/// light PDF plus CSV.
class PartyStatementsScreen extends StatelessWidget {
  const PartyStatementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(AppSpace.lg),
      child: StatementBody(),
    );
  }
}

/// Opens the statement generator pre-locked to one party (used from
/// the Customers/Agents lists).
void showPartyStatementDialog(BuildContext context, Party party) {
  showDialog(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: 960, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: StatementBody(fixedParty: party),
        ),
      ),
    ),
  );
}

class StatementBody extends ConsumerStatefulWidget {
  const StatementBody({super.key, this.fixedParty});

  final Party? fixedParty;

  @override
  ConsumerState<StatementBody> createState() => _StatementBodyState();
}

class _StatementBodyState extends ConsumerState<StatementBody> {
  String _type = 'agent';
  String? _partyId;
  DateTimeRange? _range;
  bool _visasOnly = true;

  static final _d = DateFormat('d MMM yy');
  static final _n = NumberFormat('#,##0', 'en_PK');
  String _rs(int v) => v < 0 ? '(${_n.format(-v)})' : _n.format(v);

  DateTimeRange get _effectiveRange =>
      _range ??
      DateTimeRange(
        start: DateTime(DateTime.now().year, DateTime.now().month - 2, 1),
        end: DateTime.now(),
      );

  bool _inScope(FinTxn t) => !_visasOnly || t.dept == 'visas';

  @override
  void initState() {
    super.initState();
    final fixed = widget.fixedParty;
    if (fixed != null) {
      _type = fixed.type;
      _partyId = fixed.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    final parties = (ref.watch(partiesProvider).value ?? const [])
        .where((p) => p.enabled && p.type == _type)
        .toList(growable: false);
    final txns = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
    final party = widget.fixedParty ??
        parties.where((p) => p.id == _partyId).firstOrNull;
    final range = _effectiveRange;
    final rangeEnd = range.end.add(const Duration(days: 1));

    // Statement math: opening = party opening + everything in scope
    // before the range; lines = in-scope vouchers inside the range.
    int opening = 0;
    final lines = <StatementLine>[];
    List<int> aging = const [0, 0, 0, 0];
    if (party != null) {
      opening = party.openingPkr;
      final mine = txns
          .where((t) =>
              !t.voided &&
              t.approved &&
              t.partyId == party.id &&
              _inScope(t))
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      var bal = opening;
      for (final t in mine) {
        final signed = partySignedAmount(party, t);
        if (signed == 0) continue;
        if (t.date.isBefore(range.start)) {
          opening += signed;
          bal = opening;
          continue;
        }
        if (!t.date.isBefore(rangeEnd)) continue;
        bal += signed;
        lines.add(StatementLine(
          date: t.date,
          voucherLabel: t.voucher.label,
          ref: t.refNo,
          details: t.description.isEmpty
              ? t.voucher.label
              : t.description,
          debit: signed > 0 ? signed : 0,
          credit: signed < 0 ? -signed : 0,
          balance: bal,
        ));
      }
      aging = partyAging(party, txns.where(_inScope).toList(),
          DateTime.now());
    }
    final closing = lines.isEmpty ? opening : lines.last.balance;
    final totalDebit = lines.fold<int>(0, (a, l) => a + l.debit);
    final totalCredit = lines.fold<int>(0, (a, l) => a + l.credit);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                  widget.fixedParty != null
                      ? 'Statement — ${widget.fixedParty!.name}'
                      : 'Account Statements',
                  style: AppType.h2()),
            ),
            if (party != null && perms.can('export')) ...[
              IconButton(
                tooltip: 'Export CSV',
                icon: const Icon(Icons.table_view_outlined, size: 20),
                onPressed: () => exportCsv(
                  'statement-${party.name}',
                  const [
                    'Date', 'Voucher', 'Ref', 'Details', //
                    'Debit', 'Credit', 'Balance'
                  ],
                  [
                    for (final l in lines)
                      [
                        _d.format(l.date),
                        l.voucherLabel,
                        l.ref,
                        l.details,
                        '${l.debit}',
                        '${l.credit}',
                        '${l.balance}',
                      ],
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => printPartyStatementPdf(
                  party: party,
                  from: range.start,
                  to: range.end,
                  scopeLabel:
                      _visasOnly ? 'Visa services' : 'All departments',
                  opening: opening,
                  lines: lines,
                  aging: aging,
                  docSettings:
                      ref.read(docSettingsProvider).value,
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined,
                    size: 17),
                label: const Text('Statement PDF'),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        // Controls row.
        Wrap(
          spacing: AppSpace.sm + 2,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.fixedParty == null) ...[
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'agent', label: Text('B2B Agents')),
                  ButtonSegment(
                      value: 'customer', label: Text('Customers')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() {
                  _type = s.first;
                  _partyId = null;
                }),
              ),
              SizedBox(
                width: 260,
                child: DropdownButtonFormField<String>(
                  initialValue: _partyId,
                  isExpanded: true,
                  hint: Text(
                      'Select ${_type == 'agent' ? 'agent' : 'customer'}…'),
                  items: [
                    for (final p in parties)
                      DropdownMenuItem(
                          value: p.id, child: Text(p.name)),
                  ],
                  onChanged: (v) => setState(() => _partyId = v),
                  decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10)),
                ),
              ),
            ],
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate:
                      DateTime.now().add(const Duration(days: 1)),
                  initialDateRange: _range,
                );
                if (picked != null) setState(() => _range = picked);
              },
              icon: const Icon(Icons.date_range, size: 16),
              label: Text(
                  '${_d.format(range.start)} → ${_d.format(range.end)}'),
            ),
            FilterChip(
              label: const Text('Visas only'),
              selected: _visasOnly,
              onSelected: (v) => setState(() => _visasOnly = v),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        if (party == null)
          Expanded(
            child: Center(
              child: Text(
                  'Select a party to build their visa statement.',
                  style:
                      AppType.body(color: AppColors.textTertiary)),
            ),
          )
        else ...[
          // Summary chips.
          Wrap(
            spacing: AppSpace.sm + 2,
            runSpacing: AppSpace.sm,
            children: [
              _chip('Opening', 'Rs ${_rs(opening)}'),
              _chip('Invoiced', 'Rs ${_rs(totalDebit)}'),
              _chip(party.isReceivable ? 'Received' : 'Paid',
                  'Rs ${_rs(totalCredit)}'),
              _chip('Closing', 'Rs ${_rs(closing)}', strong: true),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: lines.isEmpty
                ? Center(
                    child: Text(
                        'No ${_visasOnly ? 'visa ' : ''}vouchers for '
                        '${party.name} in this period.',
                        style: AppType.bodySmall(
                            color: AppColors.textTertiary)),
                  )
                : Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius:
                          BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.ink100),
                    ),
                    child: ListView.separated(
                      padding: const EdgeInsets.all(AppSpace.sm),
                      itemCount: lines.length,
                      separatorBuilder: (_, _) => const Divider(
                          height: 1, color: AppColors.ink50),
                      itemBuilder: (context, i) {
                        final l = lines[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.sm, vertical: 8),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 64,
                                child: Text(_d.format(l.date),
                                    style: AppType.bodySmall()
                                        .copyWith(fontSize: 11.5)),
                              ),
                              SizedBox(
                                width: 110,
                                child: Text(l.voucherLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodySmall()
                                        .copyWith(
                                            fontWeight:
                                                FontWeight.w700,
                                            fontSize: 11.5)),
                              ),
                              Expanded(
                                child: Text(
                                    '${l.ref.isEmpty ? '' : '${l.ref} · '}'
                                    '${l.details}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodySmall()
                                        .copyWith(fontSize: 11.5)),
                              ),
                              SizedBox(
                                width: 84,
                                child: Text(
                                    l.debit == 0
                                        ? ''
                                        : _rs(l.debit),
                                    textAlign: TextAlign.right,
                                    style: AppType.bodySmall()
                                        .copyWith(fontSize: 11.5)),
                              ),
                              SizedBox(
                                width: 84,
                                child: Text(
                                    l.credit == 0
                                        ? ''
                                        : _rs(l.credit),
                                    textAlign: TextAlign.right,
                                    style: AppType.bodySmall(
                                            color:
                                                AppColors.success)
                                        .copyWith(fontSize: 11.5)),
                              ),
                              SizedBox(
                                width: 92,
                                child: Text(_rs(l.balance),
                                    textAlign: TextAlign.right,
                                    style: AppType.bodySmall()
                                        .copyWith(
                                            fontWeight:
                                                FontWeight.w800,
                                            fontSize: 11.5)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ],
    );
  }

  Widget _chip(String label, String value, {bool strong = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: 8),
      decoration: BoxDecoration(
        color: strong ? AppColors.gold100 : AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
            color: strong ? AppColors.gold300 : AppColors.ink100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(),
              style: AppType.eyebrow(color: AppColors.textTertiary)
                  .copyWith(fontSize: 8.5, letterSpacing: 1.4)),
          Text(value,
              style: AppType.h3().copyWith(
                  fontSize: strong ? 16 : 14,
                  color: strong
                      ? AppColors.ink500
                      : AppColors.textPrimary)),
        ],
      ),
    );
  }
}
