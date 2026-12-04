import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Bank reconciliation: pick a cash/bank account, enter the statement's
/// closing balance, then tick each ledger entry that appears on the
/// statement. Cleared balance updates live; the goal is DIFFERENCE = 0.
/// Ticks persist on the vouchers, so a reconciliation can be resumed
/// any time.
/// ─────────────────────────────────────────────────────────────────────────

class BankReconcileScreen extends ConsumerStatefulWidget {
  const BankReconcileScreen({super.key});

  @override
  ConsumerState<BankReconcileScreen> createState() =>
      _BankReconcileScreenState();
}

class _BankReconcileScreenState
    extends ConsumerState<BankReconcileScreen> {
  String? _accountId;
  final _statement = TextEditingController();

  @override
  void dispose() {
    _statement.dispose();
    super.dispose();
  }

  String _rs(int v) => 'PKR ${NumberFormat('#,##0').format(v)}';

  @override
  Widget build(BuildContext context) {
    final accounts = (ref.watch(finAccountsProvider).value ?? const [])
        .where((a) => a.enabled && a.isCash)
        .toList(growable: false);
    final txns = (ref.watch(finTxnsProvider).value ?? const [])
        .where((t) => !t.voided && t.approved)
        .toList(growable: false);

    final account = accounts
        .cast<FinAccount?>()
        .firstWhere((a) => a!.id == _accountId, orElse: () => null);

    // Ledger rows touching this account, newest first.
    final rows = account == null
        ? const <FinTxn>[]
        : (txns
                .where((t) =>
                    t.debitAccountId == account.id ||
                    t.creditAccountId == account.id)
                .toList()
          ..sort((a, b) => b.date.compareTo(a.date)));

    int signed(FinTxn t) =>
        t.debitAccountId == account!.id ? t.amountPkr : -t.amountPkr;
    final opening = account?.openingPkr ?? 0;
    final book =
        opening + rows.fold<int>(0, (s, t) => s + signed(t));
    final cleared = opening +
        rows
            .where((t) => t.reconciled)
            .fold<int>(0, (s, t) => s + signed(t));
    // The closing balance is judged by the ledger's one parser
    // (parsePkr), not by stripping every non-digit: the old strip
    // turned "250,000.50" into 25000050 — a 100× figure the
    // RECONCILED state was then computed from (audit F-9). A real
    // paisa fraction is rejected with a visible reason, exactly as
    // the journal rejects it; the sign is judged here because
    // parsePkr refuses negatives and an overdrawn account still has
    // to reconcile.
    final statementText = _statement.text.trim();
    int? statement;
    String? statementError;
    if (statementText.isEmpty) {
      statement = 0;
    } else {
      var magnitude = statementText;
      var negative = false;
      if (magnitude.startsWith('-')) {
        negative = true;
        magnitude = magnitude.substring(1).trim();
      } else if (magnitude.startsWith('(') && magnitude.endsWith(')')) {
        negative = true;
        magnitude = magnitude.substring(1, magnitude.length - 1).trim();
      }
      final parsed = parsePkr(magnitude);
      if (parsed == null) {
        statementError = 'Enter the closing balance in whole rupees, '
            'e.g. 250,000';
      } else {
        statement = negative ? -parsed : parsed;
      }
    }
    final diff = statement == null ? null : statement - cleared;

    // Bank Reconciliation had no page padding: the screen where a
    // human ticks off real bank lines against the ledger sat flush
    // against the rail, with nothing between the rail and the first
    // tick box.
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child:
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Bank Reconciliation',
            style: AppType.h2().copyWith(fontSize: 24)),
        const SizedBox(height: 4),
        Text(
            'Tick every entry that appears on the bank statement. '
            'You are reconciled when the difference reads zero.',
            style: AppType.bodySmall().copyWith(fontSize: 12.5)),
        const SizedBox(height: AppSpace.md),
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: DropdownButtonFormField<String>(
                initialValue: _accountId,
                isExpanded: true,
                hint: const Text('Cash / bank account'),
                items: [
                  for (final a in accounts)
                    DropdownMenuItem(
                        value: a.id,
                        child: Text(a.name,
                            overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
            SizedBox(
              width: 220,
              child: TextField(
                controller: _statement,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    labelText: 'Statement closing balance (PKR)',
                    errorText: statementError,
                    isDense: true),
              ),
            ),
          ],
        ),
        if (account != null) ...[
          const SizedBox(height: AppSpace.md),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            _chip('Book balance', _rs(book), cc.ink700),
            _chip('Cleared balance', _rs(cleared), cc.gold700),
            _chip(
                'Difference',
                // No figure is shown while the typed balance cannot
                // be read — a difference computed from a misparsed
                // balance is worse than none (audit F-9).
                diff == null ? '—' : _rs(diff.abs()),
                diff == 0 ? cc.success : cc.error,
                strong: true),
            if (diff == 0 && statement != 0)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0x221E8E5A),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text('RECONCILED',
                    style: AppType.eyebrow(color: cc.success)
                        .copyWith(fontSize: 10, letterSpacing: 1.6)),
              ),
          ]),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text('No entries on this account yet.',
                        style: AppType.body()))
                : ListView.separated(
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final t = rows[i];
                      final isIn = t.debitAccountId == account.id;
                      return CheckboxListTile(
                        value: t.reconciled,
                        dense: true,
                        controlAffinity:
                            ListTileControlAffinity.leading,
                        // Awaited through runGuarded: the old
                        // fire-and-forget write meant a failed tick
                        // silently didn't stick — the operator
                        // ticked 40 lines and some never saved
                        // (audit H-9). The checkbox reads from the
                        // stream, so a failure now says so and the
                        // tick visibly stays off.
                        onChanged: (v) async {
                          await runGuarded(
                              context,
                              () => ref
                                  .read(adminRepoProvider)
                                  .saveDoc('finTxns', t.id,
                                      {'reconciled': v ?? false},
                                      logAs:
                                          'Reconcile ${t.refNo.isEmpty ? t.id : t.refNo}'));
                        },
                        title: Text(
                            '${DateFormat('d MMM yy').format(t.date)} · '
                            '${t.voucher.label}'
                            '${t.refNo.isEmpty ? '' : ' · ${t.refNo}'}',
                            style:
                                AppType.h3().copyWith(fontSize: 13.5)),
                        subtitle: Text(t.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall()
                                .copyWith(fontSize: 11.5)),
                        secondary: Text(
                            '${isIn ? '+' : '−'}${_rs(t.amountPkr)}',
                            style: AppType.price(
                                    color: isIn
                                        ? cc.success
                                        : cc.error)
                                .copyWith(fontSize: 14)),
                      );
                    },
                  ),
          ),
        ] else
          Expanded(
            child: Center(
                child: Text('Pick a cash or bank account to begin.',
                    style: AppType.body())),
          ),
      ]),
    );
  }

  Widget _chip(String label, String value, Color color,
          {bool strong = false}) =>
      Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
              color: strong ? color : cc.line,
              width: strong ? 1.4 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label.toUpperCase(),
                  style: AppType.eyebrow(color: cc.textTertiary)
                      .copyWith(fontSize: 8.5, letterSpacing: 1.4)),
              Text(value,
                  style: AppType.h3(color: color)
                      .copyWith(fontSize: 15)),
            ]),
      );
}
