import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/doc_numbers.dart';
import '../../data/finance_providers.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';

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
  int get value =>
      int.tryParse(amount.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
}

class JournalEntryScreen extends ConsumerStatefulWidget {
  const JournalEntryScreen({super.key});

  @override
  ConsumerState<JournalEntryScreen> createState() =>
      _JournalEntryScreenState();
}

class _JournalEntryScreenState extends ConsumerState<JournalEntryScreen> {
  final _description = TextEditingController();
  DateTime _date = DateTime.now();
  final List<_JLine> _lines = [_JLine(), _JLine()..debit = false];
  bool _saving = false;
  String? _savedRef;

  @override
  void dispose() {
    _description.dispose();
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

  Future<String> _clearingAccountId(List<FinAccount> accounts) async {
    for (final a in accounts) {
      if (a.name == 'Journal Clearing') return a.id;
    }
    return ref.read(adminRepoProvider).addDoc(
        'finAccounts',
        const FinAccount(
          name: 'Journal Clearing',
          type: AccountType.equity,
          group: 'System',
          notes: 'System account: nets to zero across every compound '
              'journal entry. Do not post to it directly.',
        ).toMap(),
        logAs: 'System account Journal Clearing');
  }

  Future<void> _save(List<FinAccount> accounts) async {
    setState(() => _saving = true);
    try {
      final clearingId = await _clearingAccountId(accounts);
      // Dated by the ENTRY's date, suffixed by the wall clock — the
      // old `ms % 9000 + 1000` wrapped every nine seconds, so two
      // journal entries filed moments apart carried one reference
      // between them.
      final refNo = docNumber('JV', on: _date);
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
      final db = FirebaseFirestore.instance;
      final batch = db.batch();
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
            ).toMap());
      }
      await batch.commit();
      await ref.read(adminRepoProvider).logChange(
          action: 'journal',
          summary: 'Compound journal $refNo posted '
              '(${_lines.length} lines${canApprove ? '' : ', awaiting approval'})');
      setState(() => _savedRef = refNo);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: AppColors.error,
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
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_outline,
              size: 40, color: AppColors.textTertiary),
          const SizedBox(height: AppSpace.md),
          Text('Journal posting is restricted', style: AppType.h3()),
          const SizedBox(height: 4),
          Text(
              'Ask your Accounts Admin for the "journal" permission '
              'in Finance Users.',
              style: AppType.bodySmall()),
        ]),
      );
    }
    final accounts = (ref.watch(finAccountsProvider).value ?? const [])
        .where((a) => a.enabled && a.name != 'Journal Clearing')
        .toList(growable: false);

    if (_savedRef != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.check_circle,
              size: 52, color: AppColors.success),
          const SizedBox(height: AppSpace.md),
          Text('Journal $_savedRef posted',
              style: AppType.h2().copyWith(fontSize: 22)),
          const SizedBox(height: 6),
          Text('${_lines.length} lines · ${_rs(_drTotal)} balanced',
              style: AppType.body()),
          const SizedBox(height: AppSpace.lg),
          FilledButton.icon(
            onPressed: _reset,
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.ink800),
            icon: const Icon(Icons.add, size: 17),
            label: const Text('New journal entry'),
          ),
        ]),
      );
    }

    // Journal Entry had no page padding either — the one screen in the
    // console where a human types a compound double-entry by hand, with
    // its first field hard against the navigation rail. A ListView takes
    // its padding directly, so this costs no nesting.
    return ListView(padding: const EdgeInsets.all(AppSpace.md), children: [
      Text('Compound Journal Entry',
          style: AppType.h2().copyWith(fontSize: 24)),
      const SizedBox(height: 4),
      Text(
          'Any number of debit and credit lines; posts only when the '
          'entry balances. Lines settle through the system Journal '
          'Clearing account, so every ledger and report stays exact.',
          style: AppType.bodySmall().copyWith(fontSize: 12.5)),
      const SizedBox(height: AppSpace.md),
      Wrap(spacing: AppSpace.md, runSpacing: AppSpace.sm, children: [
        SizedBox(
          width: 320,
          child: TextField(
            controller: _description,
            decoration: const InputDecoration(
                labelText: 'Narration / description', isDense: true),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(2023),
              lastDate: DateTime.now().add(const Duration(days: 30)),
            );
            if (picked != null) setState(() => _date = picked);
          },
          icon: const Icon(Icons.event, size: 16),
          label: Text(DateFormat('d MMM yyyy').format(_date)),
        ),
      ]),
      const SizedBox(height: AppSpace.md),
      // Lines
      for (final (i, l) in _lines.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Container(
            padding: const EdgeInsets.all(AppSpace.sm + 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color:
                      l.debit ? AppColors.ink200 : AppColors.gold400),
            ),
            child: Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Debit')),
                    ButtonSegment(value: false, label: Text('Credit')),
                  ],
                  selected: {l.debit},
                  onSelectionChanged: (s) =>
                      setState(() => l.debit = s.first),
                  style: const ButtonStyle(
                      visualDensity: VisualDensity.compact),
                ),
                SizedBox(
                  width: 280,
                  child: DropdownButtonFormField<String>(
                    initialValue: l.accountId,
                    isExpanded: true,
                    hint: const Text('Account'),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(
                            value: a.id,
                            child: Text('${a.name} (${a.type.label})',
                                overflow: TextOverflow.ellipsis,
                                style: AppType.body(
                                        color: AppColors.ink900)
                                    .copyWith(fontSize: 13.5))),
                    ],
                    onChanged: (v) =>
                        setState(() => l.accountId = v),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: l.amount,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Amount (PKR)', isDense: true),
                  ),
                ),
                if (_lines.length > 2)
                  IconButton(
                    onPressed: () => setState(() {
                      _lines.removeAt(i).dispose();
                    }),
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Remove line',
                  ),
              ],
            ),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _lines.add(_JLine())),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Add line'),
        ),
      ),
      const Divider(height: AppSpace.xl),
      Wrap(
        spacing: AppSpace.lg,
        runSpacing: AppSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Debits: ${_rs(_drTotal)}',
              style: AppType.h3().copyWith(fontSize: 15)),
          Text('Credits: ${_rs(_crTotal)}',
              style: AppType.h3().copyWith(fontSize: 15)),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _balanced
                  ? const Color(0x221E8E5A)
                  : const Color(0x22B3442E),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
                _balanced
                    ? 'BALANCED'
                    : 'OUT BY ${_rs((_drTotal - _crTotal).abs())}',
                style: AppType.eyebrow(
                        color: _balanced
                            ? AppColors.success
                            : AppColors.error)
                    .copyWith(fontSize: 10, letterSpacing: 1.4)),
          ),
          if (_saving)
            const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5))
          else
            FilledButton.icon(
              onPressed:
                  _balanced ? () => _save(accounts) : null,
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ink800,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 15)),
              icon: const Icon(Icons.post_add, size: 17),
              label: const Text('Post journal'),
            ),
        ],
      ),
      const SizedBox(height: AppSpace.xl),
    ]);
  }
}
