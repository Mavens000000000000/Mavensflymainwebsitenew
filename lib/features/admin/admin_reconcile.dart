import 'package:cloud_firestore/cloud_firestore.dart'
    show FirebaseException, FirebaseFirestore;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/models/cms_models.dart' show InvoiceDoc;
import '../../data/models/finance_models.dart';
import '../../data/payment_rows.dart';
import 'admin_providers.dart';
import 'payment_entry.dart' show openPaidNumber, tagsOfPayment;
import 'widgets/admin_ui.dart';
import 'widgets/entry_shell.dart' show looksLikeCash;
import 'widgets/payment_tags.dart';
import 'widgets/posting_ui.dart' show LineWithBelow;
import 'widgets/search_picker.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Bank reconciliation: pick a cash/bank account, enter the statement's
/// closing balance, then tick each ledger entry that appears on the
/// statement. Cleared balance updates live; the goal is DIFFERENCE = 0.
/// Ticks persist on the vouchers, so a reconciliation can be resumed
/// any time.
///
/// A payment that was shared over several invoices is one line and one
/// tick: the bank's statement has one deposit of it (owner, 23 Dec 2026).
/// ─────────────────────────────────────────────────────────────────────────

/// How many parts of a payment the database takes in one write whatever it
/// counts: it looks up the invoice of each, and refuses a write that needs
/// more than twenty look-ups.
const _partsPerStep = 7;

/// Ticks a line against the bank's statement, or takes its tick off: a payment
/// with all its parts in one write, so that it is ticked or it is not. Only
/// one over more invoices than the database looks up at once goes in steps;
/// when the connection goes in between, it stands half ticked and says so.
Future<void> _tick(AdminRepo repo, LedgerRow row, bool on) async {
  final t = row.first;
  if (!row.isShared) {
    return repo.saveDoc('finTxns', t.id, {'reconciled': on},
        logAs: 'Reconcile ${t.refNo.isEmpty ? t.id : t.refNo}');
  }
  final db = FirebaseFirestore.instance;
  Future<void> write(Iterable<String> parts) {
    final batch = db.batch();
    for (final id in parts) {
      batch.update(db.collection('finTxns').doc(id), {'reconciled': on});
    }
    return batch.commit();
  }

  final parts = [
    for (final t in row.txns)
      if (t.reconciled != on) t.id,
  ];
  try {
    await write(parts);
  } on FirebaseException catch (e) {
    if (e.code != 'permission-denied' || parts.length <= _partsPerStep) {
      rethrow;
    }
    for (var i = 0; i < parts.length; i += _partsPerStep) {
      await write(parts.skip(i).take(_partsPerStep));
    }
  }
  // The ticks are in. A note that cannot be written does not undo them.
  try {
    await repo.logChange(
        action: 'save',
        summary: 'Reconcile ${row.number} '
            '(${parts.length} ${parts.length == 1 ? 'entry' : 'entries'})');
  } catch (_) {/* only the note is missing */}
}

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

  String _rs(num v) => 'PKR ${MoneyFormat().format(v)}';

  @override
  Widget build(BuildContext context) {
    // Ticking writes to the ledger — a view-only finance user could
    // tick boxes here while every other finance screen checked the
    // permission matrix (the journal screen locks outright). Ticks
    // need posting rights; the screen stays readable without them.
    final canTick = ref.watch(finPermsProvider).can('post');
    // No balance before the accounts and the entries are there: a book
    // balance of the opening alone was read as the true one.
    final accountsAsync = ref.watch(finAccountsProvider);
    final txnsAsync = ref.watch(finTxnsProvider);
    if (!accountsAsync.hasValue || !txnsAsync.hasValue) {
      return AsyncSection<Object>(
          value: accountsAsync.hasValue ? txnsAsync : accountsAsync,
          what: 'the ledger',
          onRetry: () {
            ref.invalidate(finAccountsProvider);
            ref.invalidate(finTxnsProvider);
          },
          builder: (_) => const SizedBox.shrink());
    }
    final accounts = accountsAsync.value!
        .where((a) => a.enabled && a.isCash)
        .toList(growable: false);
    final txns = txnsAsync.value!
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

    // One line for a payment, as the bank has one deposit of it. The figures
    // below go through the entries one by one.
    final papers = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final lines = account == null
        ? const <LedgerRow>[]
        : ledgerRows(rows,
            byParty: false,
            side: (t) => '${t.debitAccountId == account.id}',
            onPaper: paymentNumbersOnPaper(papers));
    final invoices = {
      for (final d in papers)
        if (d.kind == 'invoice') d.number: d,
    };
    // The window of an invoice reads from here whose it is.
    ref.watch(partiesProvider);

    num signed(FinTxn t) =>
        t.debitAccountId == account!.id ? t.amountPkr : -t.amountPkr;
    final opening = account?.openingPkr ?? 0;
    final book =
        opening + rows.fold<num>(0, (s, t) => s + signed(t));
    final cleared = opening +
        rows
            .where((t) => t.reconciled)
            .fold<num>(0, (s, t) => s + signed(t));
    // The closing balance is judged by the ledger's one parser
    // (parsePkr), not by stripping every non-digit: the old strip
    // turned "250,000.50" into 25000050 — a 100× figure the
    // RECONCILED state was then computed from (audit F-9). A real
    // paisa fraction is rejected with a visible reason, exactly as
    // the journal rejects it; the sign is judged here because
    // parsePkr refuses negatives and an overdrawn account still has
    // to reconcile.
    final statementText = _statement.text.trim();
    num? statement;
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
        statementError = 'Enter the closing balance as an amount, '
            'e.g. 250,000 or 250,000.50';
      } else {
        statement = negative ? -parsed : parsed;
      }
    }
    final diff = statement == null ? null : statement - cleared;

    // Bank Reconciliation had no page padding: the screen where a
    // human ticks off real bank lines against the ledger sat flush
    // against the rail, with nothing between the rail and the first
    // tick box.
    // A zero-balance account reconciles too: the old `statement != 0`
    // guard meant an account whose statement genuinely closes at
    // Rs 0 could never show RECONCILED. What matters is that a
    // balance was actually entered, not that it is non-zero.
    final reconciled = diff == 0 && statementText.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child:
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // The shared SectionToolbar (§2.18) — the hand-written
        // title drifted from every other console screen.
        const SectionToolbar(
          title: 'Bank Reconciliation',
          subtitle: 'Tick every entry that appears on the bank '
              'statement. You are reconciled when the difference '
              'reads zero.',
        ),
        const SizedBox(height: AppSpace.md),
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 300,
              child: SearchPickerField(
                label: 'Cash / bank account',
                hint: 'Choose an account',
                icon: Icons.account_balance_outlined,
                value: _accountId ?? '',
                options: [
                  for (final a in accounts)
                    PickOption(a.id, a.name,
                        subtitle: a.group,
                        tag: looksLikeCash(a) ? 'Cash' : 'Bank'),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
            SizedBox(
              width: 220,
              // Deliberately NOT MoneyField (§2.18 asked for the
              // swap only if the parsers match — they do not):
              // parsePkr accepts a pasted "PKR 250,000",
              // "250000.00" and "(1,000)" overdrawn forms and
              // rejects real paisa, while parseMoneyInput rejects
              // letters and any decimal point. Swapping the widget
              // would change which balances reconcile. The field
              // keeps parsePkr; only the tabular type is new.
              child: TextField(
                controller: _statement,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                style: AppType.bodyDense(color: cc.textPrimary)
                    .copyWith(fontSize: 14, fontFeatures: const [
                  FontFeature.tabularFigures()
                ]),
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
          // Slim summary bar (§2.18): one surface, three inline
          // figures, Difference emphasised. e2 when reconciled —
          // the bar lifts the moment the books agree.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg, vertical: AppSpace.smd),
            decoration: BoxDecoration(
              color: cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: reconciled
                      ? cc.success.withValues(alpha: .5)
                      : cc.line),
              boxShadow:
                  reconciled ? AppShadows.e2 : AppShadows.e1,
            ),
            child: Wrap(
              spacing: AppSpace.xl,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _summaryItem('Book balance', _rs(book), cc.ink700),
                _summaryItem(
                    'Cleared balance', _rs(cleared), cc.gold700),
                _summaryItem(
                    'Difference',
                    // No figure is shown while the typed balance
                    // cannot be read — a difference computed from a
                    // misparsed balance is worse than none (F-9).
                    diff == null ? '—' : _rs(diff.abs()),
                    diff == 0 ? cc.success : cc.error,
                    strong: true),
                if (reconciled)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0x221E8E5A),
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text('RECONCILED',
                        style: AppType.eyebrow(color: cc.success)
                            .copyWith(
                                fontSize: 10, letterSpacing: 1.6)),
                  ),
              ],
            ),
          ),
          if (!canTick) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
                'View only — ticking entries needs finance posting '
                'rights (Finance Users).',
                style: AppType.bodySmall(color: cc.error)),
          ],
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: lines.isEmpty
                ? const EmptyState.noneExist(
                    icon: Icons.fact_check_outlined,
                    title: 'No entries on this account yet',
                    message: 'Ledger entries for this account will '
                        'appear here to tick against the statement.',
                  )
                : ListView.separated(
                    itemCount: lines.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final row = lines[i];
                      final t = row.first;
                      final isIn = t.debitAccountId == account.id;
                      final ticked = money2(row.txns
                          .where((t) => t.reconciled)
                          .fold<num>(0, (s, t) => s + t.amountPkr));
                      // Parts that were ticked one by one, before a
                      // payment was one line.
                      final half = !row.reconciled && ticked != 0;
                      final tags = tagsOfPayment(row, invoices);
                      final narrow = MediaQuery.sizeOf(context).width < 600;
                      final small =
                          AppType.bodySmall().copyWith(fontSize: 11.5);
                      // Awaited through runGuarded: the old
                      // fire-and-forget write meant a failed tick
                      // silently didn't stick — the operator
                      // ticked 40 lines and some never saved
                      // (audit H-9). The checkbox reads from the
                      // stream, so a failure now says so and the
                      // tick visibly stays off.
                      Future<void> tick() => runGuarded(
                          context,
                          () => _tick(ref.read(adminRepoProvider), row,
                              !row.reconciled));
                      return LineWithBelow(
                        key: ValueKey('reconcile-$i'),
                        onTap: canTick ? tick : null,
                        indent: 64,
                        below: tags.isEmpty
                            ? null
                            : PaymentTags(tags,
                                most: 3,
                                onOpen: (number) =>
                                    openPaidNumber(context, ref, number)),
                        line: CheckboxListTile(
                        value: half ? null : row.reconciled,
                        tristate: true,
                        dense: true,
                        controlAffinity:
                            ListTileControlAffinity.leading,
                        onChanged: canTick ? (_) => tick() : null,
                        // On a phone the number has a line of its own: it
                        // is read against the bank's paper, whole.
                        title: Text(
                            [
                              '${DateFormat('d MMM yy').format(t.date)} · '
                                  '${t.voucher.label}',
                              if (row.number.isNotEmpty) row.number,
                            ].join(narrow ? '\n' : ' · '),
                            style:
                                AppType.h3().copyWith(fontSize: 13.5)),
                        subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  row.isShared
                                      ? paymentWords(row)
                                      : t.description,
                                  maxLines: row.isShared ? 3 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: small),
                              if (half)
                                Text(
                                    'Ticked so far: ${_rs(ticked)} of '
                                    '${_rs(row.amountPkr)}.'
                                    '${canTick ? ' Press to tick the rest.' : ''}',
                                    style: small.copyWith(
                                        color: cc.warning,
                                        fontWeight: FontWeight.w600)),
                            ]),
                        secondary: Text(
                            '${isIn ? '+' : '−'}${_rs(row.amountPkr)}',
                            style: AppType.price(
                                    color: isIn
                                        ? cc.success
                                        : cc.error)
                                .copyWith(fontSize: 14)),
                      ));
                    },
                  ),
          ),
        ] else
          const Expanded(
            child: EmptyState.noneExist(
              icon: Icons.account_balance_outlined,
              title: 'Pick a cash or bank account',
              message: 'Choose an account above and enter the '
                  'statement closing balance to begin reconciling.',
            ),
          ),
      ]),
    );
  }

  /// One figure in the summary bar: letterspaced label over a
  /// tabular value, no box of its own — the bar is the surface.
  /// [strong] (Difference) steps up a size.
  Widget _summaryItem(String label, String value, Color color,
          {bool strong = false}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label.toUpperCase(),
              style: AppType.eyebrow(color: cc.textTertiary)
                  .copyWith(fontSize: 8.5, letterSpacing: 1.4)),
          Text(value,
              style: AppType.h3(color: color).copyWith(
                  fontSize: strong ? 18 : 15,
                  fontFeatures: const [
                    FontFeature.tabularFigures()
                  ])),
        ],
      );
}
