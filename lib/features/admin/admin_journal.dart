import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/doc_numbers.dart';
import '../../data/finance_providers.dart';
import '../../data/import_dedupe.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Compound (multi-line) journal entries — QuickBooks-style: any number
/// of debit and credit lines, saved only when the entry balances.
///
/// Implementation preserves the existing single-pair ledger engine: each
/// line posts one FinTxn against the system "Journal Clearing" account,
/// which nets to exactly zero per entry — every existing ledger, party
/// statement, trial balance and P&L keeps working untouched.
/// ─────────────────────────────────────────────────────────────────────────

class _JLine {
  String? accountId;
  bool debit = true;
  final amount = TextEditingController();
  void dispose() => amount.dispose();

  /// The one shared money parser (spec §3). An unusable amount reads
  /// as 0 here — which keeps the entry unbalanced and Post disabled,
  /// exactly as before — but the MoneyField now shows WHY inline on
  /// the offending line instead of the entry silently reading
  /// "OUT BY Rs X" with no culprit named (audit M-4).
  int get value => parseMoneyInput(amount.text).value ?? 0;
}

class JournalEntryScreen extends ConsumerStatefulWidget {
  const JournalEntryScreen({super.key});

  @override
  ConsumerState<JournalEntryScreen> createState() =>
      _JournalEntryScreenState();
}

class _JournalEntryScreenState extends ConsumerState<JournalEntryScreen> {
  final _description = TextEditingController();
  // Lets a refused post scroll back to the narration at the top —
  // the Post button sits at the very bottom of the list, so an
  // error up there was invisible from where the operator stands
  // (audit M-1).
  final _scroll = ScrollController();
  DateTime _date = DateTime.now();
  final List<_JLine> _lines = [_JLine(), _JLine()..debit = false];
  bool _saving = false;
  String? _savedRef;

  /// Minted once per entry form, cleared on reset. A retry used to
  /// mint a fresh JV reference, so nothing could recognise the entry
  /// an earlier attempt had already posted — and the ledger got two
  /// (audit P-01; the voucher dialog's _refNo pattern).
  String? _refNo;

  @override
  void dispose() {
    _description.dispose();
    _scroll.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  int get _drTotal =>
      _lines.where((l) => l.debit).fold(0, (s, l) => s + l.value);
  int get _crTotal =>
      _lines.where((l) => !l.debit).fold(0, (s, l) => s + l.value);
  bool get _balanced =>
      _drTotal > 0 && _drTotal == _crTotal &&
      _lines.every((l) => l.accountId != null && l.value > 0);

  String _rs(int v) => 'PKR ${NumberFormat('#,##0').format(v)}';

  String? _existingClearingId(List<FinAccount> accounts) {
    for (final a in accounts) {
      if (a.name == 'Journal Clearing') return a.id;
    }
    return null;
  }

  Future<void> _save(List<FinAccount> accounts) async {
    // A journal with no narration is unauditable — every line lands
    // as "(compound JV-…)" and nobody can say what it was for
    // (audit M-2). Refuse, and scroll to the field.
    if (_description.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: const Text('Write a narration first — it is '
              'what the ledger shows for this entry.')));
      if (_scroll.hasClients) {
        _scroll.animateTo(0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
      return;
    }
    // Posting is irreversible — read the totals back before the
    // batch lands (audit M-2; Void/Delete already confirmed).
    final sure = await confirmDialog(context,
        title: 'Post this journal?',
        message:
            '${_lines.length} lines · ${_rs(_drTotal)} balanced. '
            'Posted entries can be voided for the audit trail, '
            'never edited.',
        confirmLabel: 'Post journal',
        destructive: false);
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    try {
      // Dated by the ENTRY's date, suffixed by the wall clock — the
      // old `ms % 9000 + 1000` wrapped every nine seconds, so two
      // journal entries filed moments apart carried one reference
      // between them. Minted once per form (see _refNo) — a retry
      // reuses it, and the existence check below can then recognise
      // an entry an earlier attempt already posted instead of
      // posting a second one.
      final refNo = _refNo ??= docNumber('JV', on: _date);
      final db = FirebaseFirestore.instance;
      // A previous attempt may have posted this very entry and then
      // failed on the audit note (or the connection dropped after
      // the commit). The reference is the identity: if it is
      // already in the ledger, this attempt has nothing to post.
      if (await ledgerRefExists(db, refNo, VoucherType.journal)) {
        setState(() => _savedRef = refNo);
        return;
      }
      // One WriteBatch: every line of a compound entry lands or none
      // does. The old per-line awaits could die halfway and leave the
      // Journal Clearing account permanently unbalanced — the exact
      // corruption the clearing design exists to prevent.
      //
      // approved comes from the poster's OWN finance permission: a
      // poster without approve rights files the entry for review
      // instead of straight into the reports (and firestore.rules now
      // refuses the shortcut server-side too).
      final canApprove = ref.read(finPermsProvider).can('approve');
      final batch = db.batch();
      // The clearing account is created INSIDE the batch: creating
      // it beforehand left an orphan system account behind whenever
      // the batch then failed (audit P-13).
      var clearingId = _existingClearingId(accounts);
      if (clearingId == null) {
        final clearingRef = db.collection('finAccounts').doc();
        clearingId = clearingRef.id;
        batch.set(
            clearingRef,
            const FinAccount(
              name: 'Journal Clearing',
              type: AccountType.equity,
              group: 'System',
              notes: 'System account: nets to zero across every '
                  'compound journal entry. Do not post to it '
                  'directly.',
            ).toMap());
      }
      for (final l in _lines) {
        batch.set(
            db.collection('finTxns').doc(),
            FinTxn(
              voucher: VoucherType.journal,
              date: _date,
              debitAccountId: l.debit ? l.accountId! : clearingId,
              creditAccountId: l.debit ? clearingId : l.accountId!,
              amountPkr: l.value,
              description:
                  '${_description.text.trim()} (compound $refNo)',
              refNo: refNo,
              approved: canApprove,
              // The voucher dialog stamps who posted; compound
              // journals did not, so the audit trail could not say
              // whose entry a JV line was.
              createdBy: ref.read(finPermsProvider).email,
            ).toMap());
      }
      // COMMIT POINT. Once this batch lands, the entry is in the
      // ledger; nothing after it may report total failure.
      await batch.commit();
      // Post-commit: the audit note. A failure here must not tell
      // the operator nothing was posted — that message is what
      // made them retry and double-post (audit P-01; the voucher
      // dialog's commit-point pattern).
      String? postCommitNote;
      try {
        await ref.read(adminRepoProvider).logChange(
            action: 'journal',
            summary: 'Compound journal $refNo posted '
                '(${_lines.length} lines${canApprove ? '' : ', awaiting approval'})');
      } catch (_) {
        postCommitNote = 'Journal $refNo posted. The audit note '
            'could not be saved — do not post it again.';
      }
      setState(() => _savedRef = refNo);
      if (postCommitNote != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(postCommitNote)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text(e.toString().contains('permission-denied')
                ? 'Posting needs finance posting rights — ask your '
                    'Accounts Admin (Finance Users).'
                : 'Journal failed — nothing was posted: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _reset() => setState(() {
        _savedRef = null;
        _refNo = null;
        _description.clear();
        for (final l in _lines) {
          l.dispose();
        }
        _lines
          ..clear()
          ..addAll([_JLine(), _JLine()..debit = false]);
      });

  @override
  Widget build(BuildContext context) {
    // The Finance Users matrix has a 'journal' permission; this screen
    // never consulted it — the matrix was decoration here.
    final perms = ref.watch(finPermsProvider);
    if (!perms.can('journal') && !perms.can('post')) {
      return const EmptyState.noneExist(
        icon: Icons.lock_outline,
        title: 'Journal posting is restricted',
        message: 'Ask your Accounts Admin for the "journal" '
            'permission in Finance Users.',
      );
    }
    final accounts = (ref.watch(finAccountsProvider).value ?? const [])
        .where((a) => a.enabled && a.name != 'Journal Clearing')
        .toList(growable: false);

    if (_savedRef != null) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e1,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.check_circle,
                size: 52, color: cc.success),
            const SizedBox(height: AppSpace.md),
            Text('Journal $_savedRef posted',
                style: AppType.h2().copyWith(fontSize: 22)),
            const SizedBox(height: 6),
            Text('${_lines.length} lines · ${_rs(_drTotal)} balanced',
                style: AppType.body()),
            const SizedBox(height: AppSpace.lg),
            FilledButton.icon(
              onPressed: _reset,
              // Ice primary, same grammar as Post below — the navy
              // fill was the one primary in the console that did
              // not use the accent (§2.6).
              style: FilledButton.styleFrom(
                  backgroundColor: cc.ink800,
                  foregroundColor: cc.onAccent),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('New journal entry'),
            ),
          ]),
        ),
      );
    }

    // Journal Entry had no page padding either — the one screen in the
    // console where a human types a compound double-entry by hand, with
    // its first field hard against the navigation rail. A ListView takes
    // its padding directly, so this costs no nesting.
    //
    // The totals + Post bar is PINNED below the scroll (audit M-1):
    // with many lines it used to sit below the fold, so the operator
    // typed blind and had to scroll to learn whether the entry
    // balanced or whether Post was even enabled.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.all(AppSpace.md),
              children: [
                // Shared SectionToolbar (premium pass) — same
                // title/subtitle words, console header grammar.
                const SectionToolbar(
                  title: 'Compound Journal Entry',
                  subtitle: 'Any number of debit and credit lines; '
                      'posts only when the entry balances. Lines '
                      'settle through the system Journal Clearing '
                      'account, so every ledger and report stays '
                      'exact.',
                ),
                const SizedBox(height: AppSpace.md),
                Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.sm,
                    children: [
                      // Responsive (close-out): was a fixed 320px
                      // box. Narration is the audit sentence — it
                      // takes the full row on a phone and caps at
                      // 480 on desktop; the date button wraps
                      // under it exactly as before.
                      LayoutBuilder(builder: (context, box) {
                        final w = box.maxWidth.isFinite
                            ? box.maxWidth.clamp(240.0, 480.0)
                            : 480.0;
                        return SizedBox(
                          width: w,
                          child: TextField(
                            controller: _description,
                            decoration: const InputDecoration(
                                labelText: 'Narration / description',
                                isDense: true),
                          ),
                        );
                      }),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(2023),
                            lastDate: DateTime.now()
                                .add(const Duration(days: 30)),
                          );
                          if (picked != null) {
                            setState(() => _date = picked);
                          }
                        },
                        icon: const Icon(Icons.event, size: 16),
                        label: Text(
                            DateFormat('d MMM yyyy').format(_date)),
                      ),
                    ]),
                const SizedBox(height: AppSpace.md),
                // Lines
                for (final (i, l) in _lines.indexed)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: AppSpace.sm),
                    child: Container(
                      padding:
                          const EdgeInsets.all(AppSpace.sm + 4),
                      decoration: BoxDecoration(
                        color: cc.surface,
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                            color:
                                l.debit ? cc.ink200 : cc.gold400),
                        boxShadow: AppShadows.e1,
                      ),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text('LINE ${i + 1}',
                              style: AppType.eyebrow(
                                      color: cc.textTertiary)
                                  .copyWith(
                                      fontSize: 9.5,
                                      letterSpacing: 1.4)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: AppSpace.sm,
                            runSpacing: AppSpace.sm,
                            crossAxisAlignment:
                                WrapCrossAlignment.center,
                            children: [
                              SegmentedButton<bool>(
                                segments: const [
                                  ButtonSegment(
                                      value: true,
                                      label: Text('Debit')),
                                  ButtonSegment(
                                      value: false,
                                      label: Text('Credit')),
                                ],
                                selected: {l.debit},
                                onSelectionChanged: (s) =>
                                    setState(
                                        () => l.debit = s.first),
                                // Ice selected segment (the console
                                // accent grammar): the Material
                                // default secondaryContainer read as
                                // muted grey beside the ice Post
                                // button. Display only — selection
                                // semantics unchanged.
                                style: ButtonStyle(
                                    visualDensity:
                                        VisualDensity.compact,
                                    backgroundColor:
                                        WidgetStateProperty.resolveWith(
                                            (states) => states.contains(
                                                    WidgetState.selected)
                                                ? cc.gold600
                                                : null),
                                    foregroundColor:
                                        WidgetStateProperty.resolveWith(
                                            (states) => states.contains(
                                                    WidgetState.selected)
                                                ? Colors.white
                                                : null)),
                              ),
                              SizedBox(
                                width: 280,
                                child:
                                    DropdownButtonFormField<String>(
                                  initialValue: l.accountId,
                                  isExpanded: true,
                                  hint: const Text('Account'),
                                  items: [
                                    for (final a in accounts)
                                      DropdownMenuItem(
                                          value: a.id,
                                          child: Text(
                                              '${a.name} (${a.type.label})',
                                              overflow: TextOverflow
                                                  .ellipsis,
                                              style: AppType.body(
                                                      color: cc.ink900)
                                                  .copyWith(
                                                      fontSize: 13.5))),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => l.accountId = v),
                                ),
                              ),
                              // The shared money field (spec §3):
                              // commas are fine ("45,000"), the
                              // preview shows the exact whole-rupee
                              // value the line will post, and a bad
                              // amount errors HERE, on its own line —
                              // not as a silent 0 in the totals.
                              // ObjectKey keeps the field's state
                              // with its line when lines are removed.
                              SizedBox(
                                width: 190,
                                child: MoneyField(
                                  key: ObjectKey(l),
                                  label: 'Amount (PKR)',
                                  controller: l.amount,
                                  hintText: 'e.g. 45,000',
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              if (_lines.length > 2)
                                IconButton(
                                  onPressed: () => setState(() {
                                    _lines.removeAt(i).dispose();
                                  }),
                                  icon: const Icon(Icons.close,
                                      size: 18),
                                  tooltip: 'Remove line',
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () =>
                        setState(() => _lines.add(_JLine())),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add line'),
                  ),
                ),
              ]),
        ),
        // Pinned totals + Post bar — always on screen, however many
        // lines the entry grows to. Raised (e2 upward shadow, the
        // builder _ActionBar's) so it reads as a bar floating above
        // the page, not a page footer (§2.6).
        Container(
          decoration: BoxDecoration(
            color: cc.surface,
            border: Border(top: BorderSide(color: cc.line)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14004577),
                blurRadius: 18,
                offset: Offset(0, -5),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg, vertical: AppSpace.sm2),
          child: LayoutBuilder(builder: (context, constraints) {
            final balanceChip = _balanced
                ? const StatusChip.confirmed('BALANCED')
                // Name the actual blocker: amounts can balance
                // while a line still has no account, and "OUT BY
                // PKR 0" sent the operator hunting for a difference
                // that does not exist (audit N-11).
                : StatusChip.cancelled(
                    _lines.any((l) => l.accountId == null)
                        ? 'PICK AN ACCOUNT ON EVERY LINE'
                        : _drTotal == _crTotal
                            ? 'EVERY LINE NEEDS AN AMOUNT'
                            : 'OUT BY ${_rs((_drTotal - _crTotal).abs())}');
            final postAction = _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child:
                        CircularProgressIndicator(strokeWidth: 2.5))
                : FilledButton.icon(
                    onPressed:
                        _balanced ? () => _save(accounts) : null,
                    // Ice primary when balanced (the console's
                    // accent grammar); the disabled state is the
                    // theme's, exactly as before.
                    style: FilledButton.styleFrom(
                        backgroundColor: cc.ink800,
                        foregroundColor: cc.onAccent,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 15)),
                    icon: const Icon(Icons.post_add, size: 17),
                    label: const Text('Post journal'),
                  );
            // Below 640 the chip wraps ALONE onto its own line so
            // totals + Post always share one row on a phone (§2.6).
            if (constraints.maxWidth < 640) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Flexible(child: _total('DEBITS', _drTotal)),
                    const SizedBox(width: AppSpace.sm),
                    Flexible(child: _total('CREDITS', _crTotal)),
                    const SizedBox(width: AppSpace.sm),
                    postAction,
                  ]),
                  const SizedBox(height: AppSpace.sm),
                  balanceChip,
                ],
              );
            }
            return Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _total('DEBITS', _drTotal),
                _total('CREDITS', _crTotal),
                balanceChip,
                postAction,
              ],
            );
          }),
        ),
      ],
    );
  }

  /// One side's running total in the pinned bar: letterspaced label
  /// over a tabular figure, so the two totals line up digit for digit.
  Widget _total(String label, int value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: AppType.eyebrow(color: cc.textTertiary)
                .copyWith(fontSize: 9.5, letterSpacing: 1.4)),
        Text(_rs(value),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.h3().copyWith(
                fontSize: 14,
                fontFeatures: const [
                  FontFeature.tabularFigures()
                ])),
      ],
    );
  }
}
