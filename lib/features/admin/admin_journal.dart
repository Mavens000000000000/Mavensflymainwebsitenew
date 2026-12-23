import '../../core/utils/format.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/doc_numbers.dart';
import '../../data/finance_providers.dart';
import '../../data/fx_api.dart';
import '../../data/import_dedupe.dart';
import '../../data/models/finance_models.dart';
import '../../data/voucher_party.dart' show partyPostingProblem;
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/account_picker.dart';
import 'widgets/posting_ui.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Compound (multi-line) journal entries — QuickBooks-style: any number
/// of debit and credit lines, saved only when the entry balances.
///
/// Implementation preserves the existing single-pair ledger engine: each
/// line posts one FinTxn against the system "Journal Clearing" account,
/// which nets to exactly zero per entry — every existing ledger, party
/// statement, trial balance and P&L keeps working untouched. A line on
/// a receivable or payable account names its customer, agent or vendor,
/// so that party's statement moves with the trial balance.
/// ─────────────────────────────────────────────────────────────────────────

/// Why a journal may not be posted as its lines stand, or null. A line
/// on a receivable or payable account must name the customer, agent or
/// vendor it is for, filed under that account: a line naming nobody
/// moved the trial balance and the balance sheet but no statement, so
/// the books and the party balances disagreed. A disabled party, or
/// one whose sub-head is switched off or gone, is refused as the
/// Journal voucher refuses it ([partyPostingProblem]).
String? journalPartyProblem(
  List<({String? accountId, String? partyId})> lines, {
  required Map<String, FinAccount> accounts,
  required Map<String, Party> parties,
}) {
  for (final (i, l) in lines.indexed) {
    final id = l.accountId;
    if (id == null) continue;
    final receivable = isReceivableControl(id);
    if (!receivable && !isPayableControl(id)) continue;
    final name = accounts[id]?.name ?? id;
    final who = receivable ? 'customer or agent' : 'vendor';
    final p = parties[l.partyId ?? ''];
    if (p == null) {
      return 'Line ${i + 1} is on $name: choose the $who it is for.';
    }
    if (p.isReceivable != receivable) {
      return 'Line ${i + 1}: ${p.name} is not a $who. Choose the $who '
          'this line on $name is for.';
    }
    // Disabled, or a sub-head switched off or gone: refused as the
    // Journal voucher refuses it, in the same words.
    final unusable = partyPostingProblem(p, [...accounts.values]);
    if (unusable != null) return 'Line ${i + 1}: $unusable';
    // The general account is filed under the party's sub-head by the
    // server; another sub-head would put the money in the wrong one.
    final general = id == kAccountsReceivableId || id == kAccountsPayableId;
    final head = subHeadIdOf(p);
    if (!general && id != head) {
      return 'Line ${i + 1}: ${p.name} is filed under '
          '${accounts[head]?.name ?? head}. Choose that account for this '
          'line.';
    }
  }
  return null;
}

/// The control side of an account: 'ar', 'ap', or '' for any other.
String _sideOf(String? id) => id == null
    ? ''
    : isReceivableControl(id)
        ? kAccountsReceivableId
        : isPayableControl(id)
            ? kAccountsPayableId
            : '';

class _JLine {
  String? accountId;

  /// The customer, agent or vendor of a line on a receivable or
  /// payable account.
  String? partyId;
  bool debit = true;
  final amount = TextEditingController();
  void dispose() => amount.dispose();

  /// The one shared money parser (spec §3). An unusable amount reads
  /// as 0 here — which keeps the entry unbalanced and Post disabled,
  /// exactly as before — but the MoneyField now shows WHY inline on
  /// the offending line instead of the entry silently reading
  /// "OUT BY Rs X" with no culprit named (audit M-4).
  num get value => parseMoneyInput(amount.text).value ?? 0;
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

  /// The currency the lines are typed in, and rupees per one of it.
  /// The ledger is posted in rupees at this rate and keeps both.
  String _cur = 'PKR';
  final _roe = TextEditingController();
  double get _rate =>
      _cur == 'PKR' ? 1 : (double.tryParse(_roe.text.trim()) ?? 0);
  num _toPkr(num v) => _cur == 'PKR' ? v : money2(v * _rate);

  Future<void> _pickCurrency(String c) async {
    setState(() {
      _cur = c;
      _roe.text = '';
    });
    if (c == 'PKR') return;
    try {
      final stamp = await ref.read(fxApiProvider).rate(c, date: DateFormat('yyyy-MM-dd').format(_date));
      if (!mounted || _cur != c || _roe.text.isNotEmpty) return;
      if (!stamp.missing && stamp.value > 0) {
        setState(() => _roe.text = stamp.rate);
      }
    } catch (_) {
      // No daily rate: the operator types one.
    }
  }

  @override
  void dispose() {
    _roe.dispose();
    _description.dispose();
    _scroll.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  num get _drTotal =>
      money2(_lines.where((l) => l.debit).fold<num>(0, (s, l) => s + l.value));
  num get _crTotal =>
      money2(_lines.where((l) => !l.debit).fold<num>(0, (s, l) => s + l.value));
  bool get _balanced =>
      _rate > 0 &&
      _drTotal > 0 && _drTotal == _crTotal &&
      _lines.every((l) => l.accountId != null && l.value > 0);

  String _rs(num v) => '$_cur ${MoneyFormat().format(v)}';

  /// Why the lines may not be posted for want of a party, or null.
  String? _partyProblem(List<FinAccount> accounts, List<Party> parties) =>
      journalPartyProblem([
        for (final l in _lines) (accountId: l.accountId, partyId: l.partyId),
      ], accounts: {
        for (final a in accounts) a.id: a,
      }, parties: {
        for (final p in parties) p.id: p,
      });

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
    // The whole chart, switched-off accounts too, as the screen checks:
    // a switched-off sub-head is said as it is.
    final partyProblem = _partyProblem(
        ref.read(finAccountsProvider).value ?? accounts,
        ref.read(partiesProvider).value ?? const <Party>[]);
    if (partyProblem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error, content: Text(partyProblem)));
      return;
    }
    // Posting is irreversible — read the totals back before the
    // batch lands (audit M-2; Void/Delete already confirmed).
    final sure = await confirmDialog(context,
        title: 'Post this journal?',
        message:
            '${_lines.length} lines · ${_rs(_drTotal)} balanced'
            '${_cur == 'PKR' ? '' : ' = PKR ${MoneyFormat().format(_toPkr(_drTotal))} at $_rate per $_cur 1'}. '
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
      // Rupees per line at the entry's rate; a rounding rupee is put
      // on the last line of the lighter side so the entry balances.
      final pkr = [for (final l in _lines) _toPkr(l.value)];
      if (_cur != 'PKR') {
        num dr = 0, cr = 0;
        for (var i = 0; i < _lines.length; i++) {
          _lines[i].debit ? dr += pkr[i] : cr += pkr[i];
        }
        final i = _lines.lastIndexWhere((l) => l.debit == (dr < cr));
        if (i >= 0) pkr[i] = money2(pkr[i] + (dr - cr).abs());
      }
      for (final l in _lines) {
        batch.set(
            db.collection('finTxns').doc(),
            FinTxn(
              voucher: VoucherType.journal,
              date: _date,
              debitAccountId: l.debit ? l.accountId! : clearingId,
              creditAccountId: l.debit ? clearingId : l.accountId!,
              amountPkr: pkr[_lines.indexOf(l)],
              currency: _cur,
              fxRate: _cur == 'PKR' ? 1 : _rate,
              amountFx: _cur == 'PKR' ? 0 : l.value,
              // The party of a receivable or payable line, so its
              // statement moves with the trial balance.
              partyId: _sideOf(l.accountId).isEmpty ? null : l.partyId,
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
        _cur = 'PKR';
        _roe.clear();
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

    final parties = [
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        if (p.enabled) p,
    ];
    final narrated = _description.text.trim().isNotEmpty;
    final allAccounts = _lines.every((l) => l.accountId != null);
    final allAmounts = _lines.every((l) => l.value > 0);
    final equal = _drTotal > 0 && _drTotal == _crTotal;
    final anyControl = _lines.any((l) => _sideOf(l.accountId).isNotEmpty);
    final partyProblem = _partyProblem(
        ref.watch(finAccountsProvider).value ?? const <FinAccount>[],
        ref.watch(partiesProvider).value ?? const <Party>[]);
    final canPost = _balanced && partyProblem == null;

    Widget lineRow(int i, _JLine l, bool wide) {
      final debitCredit = SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: true, label: Text('Debit')),
          ButtonSegment(value: false, label: Text('Credit')),
        ],
        selected: {l.debit},
        showSelectedIcon: false,
        onSelectionChanged: (s) => setState(() => l.debit = s.first),
        style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            backgroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected)
                    ? (l.debit ? cc.ink800 : cc.gold600)
                    : null),
            foregroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? Colors.white : null)),
      );
      final account = AccountPickerField(
        key: ValueKey('journal-account-$i'),
        accounts: accounts,
        value: l.accountId,
        hint: 'Search and choose the account',
        onChanged: (v) => setState(() {
          // A party of the other side does not follow the line.
          if (_sideOf(v) != _sideOf(l.accountId)) l.partyId = null;
          l.accountId = v;
        }),
      );
      final side = _sideOf(l.accountId);
      final party = side.isEmpty
          ? null
          : _LinePartyField(
              key: ValueKey('journal-party-$i'),
              parties: [
                for (final p in parties)
                  if (p.isReceivable == (side == kAccountsReceivableId)) p,
              ],
              value: l.partyId,
              label: side == kAccountsReceivableId
                  ? 'Customer or agent *'
                  : 'Vendor *',
              onChanged: (v) => setState(() => l.partyId = v),
            );
      // The shared money field (spec §3): commas are fine, a bad
      // amount errors on its own line. ObjectKey keeps the field's
      // state with its line when lines are removed.
      final amount = MoneyField(
        key: ObjectKey(l),
        label: 'Amount ($_cur)',
        controller: l.amount,
        hintText: 'e.g. 45,000',
        onChanged: (_) => setState(() {}),
      );
      final remove = _lines.length > 2
          ? IconButton(
              onPressed: () => setState(() {
                _lines.removeAt(i).dispose();
              }),
              icon: const Icon(Icons.close, size: 18),
              tooltip: 'Remove line',
            )
          : const SizedBox(width: 40);
      final number = Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: cc.mist, shape: BoxShape.circle),
        child: Text('${i + 1}',
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontSize: 12, fontWeight: FontWeight.w700)),
      );
      return Container(
        key: ValueKey('journal-line-$i'),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
                color: l.debit ? cc.ink800 : cc.gold600, width: 3),
            bottom: BorderSide(color: cc.line),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(13, 12, 8, 12),
        child: wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                    padding: const EdgeInsets.only(top: 28), child: number),
                const SizedBox(width: 12),
                Padding(
                    padding: const EdgeInsets.only(top: 24), child: debitCredit),
                const SizedBox(width: 12),
                Expanded(
                    child: Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              account,
                              if (party != null) ...[
                                const SizedBox(height: 10),
                                party,
                              ],
                            ]))),
                const SizedBox(width: 12),
                SizedBox(width: 190, child: amount),
                remove,
              ])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    number,
                    const SizedBox(width: 10),
                    debitCredit,
                    const Spacer(),
                    if (_lines.length > 2) remove,
                  ]),
                  const SizedBox(height: 10),
                  account,
                  if (party != null) ...[
                    const SizedBox(height: 10),
                    party,
                  ],
                  const SizedBox(height: 10),
                  amount,
                ],
              ),
      );
    }

    Widget check(String text, bool ok) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 17, color: ok ? cc.success : cc.textTertiary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text,
                  style: AppType.bodySmall(
                          color: ok ? cc.textPrimary : cc.textSecondary)
                      .copyWith(fontSize: 12.5)),
            ),
          ]),
        );

    Widget figure(String label, num value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(
                child: Text(label,
                    style: AppType.bodySmall(color: cc.textSecondary))),
            Text(_rs(value),
                style: moneyStyle(color: color, weight: FontWeight.w700)),
          ]),
        );

    final summary = WorkPanel(
      key: const ValueKey('journal-entry-check'),
      title: 'Before you post',
      subtitle: 'Post unlocks when every line is ticked.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        check('Narration written', narrated),
        check('An account on every line', allAccounts),
        check('An amount on every line', allAmounts),
        check('Debits equal credits', equal),
        if (anyControl)
          check('A party on every receivable or payable line',
              partyProblem == null),
        // Why not, in the Journal voucher's words: Post stays off.
        if (anyControl && partyProblem != null)
          Padding(
            padding: const EdgeInsets.only(left: 25, bottom: 4),
            child: Text(partyProblem,
                key: const ValueKey('journal-party-problem'),
                style: AppType.bodySmall(color: cc.error)
                    .copyWith(fontSize: 12)),
          ),
        Divider(height: 24, color: cc.line),
        figure('Total debits', _drTotal),
        figure('Total credits', _crTotal),
        figure('Difference', (_drTotal - _crTotal).abs(),
            color: _drTotal == _crTotal ? cc.success : cc.error),
        Divider(height: 24, color: cc.line),
        Text(
            'Lines settle through the system Journal Clearing account, '
            'so every ledger and report stays exact. A posted journal '
            'can be voided, never edited.',
            style: AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontSize: 11.5)),
      ]),
    );

    Widget form(bool wide) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WorkPanel(
                key: const ValueKey('journal-entry-header'),
                title: '1 · What is this entry for?',
                child: Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Narration is the audit sentence: the full row
                      // on a phone, capped at 520 on a desk.
                      LayoutBuilder(builder: (context, box) {
                        final w = box.maxWidth.isFinite
                            ? box.maxWidth.clamp(240.0, 520.0)
                            : 520.0;
                        return SizedBox(
                          width: w,
                          child: TextField(
                            controller: _description,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                                labelText: 'Narration / description',
                                helperText:
                                    'What the ledger shows for this entry.',
                                isDense: true),
                          ),
                        );
                      }),
                      SizedBox(
                        width: 130,
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey('journal-currency'),
                          initialValue: _cur,
                          decoration: const InputDecoration(
                              labelText: 'Currency', isDense: true),
                          items: [
                            for (final c in <String>{
                              'PKR', 'SAR', 'USD', 'AED',
                              for (final c in ref
                                      .watch(fxCurrenciesProvider)
                                      .value ??
                                  const <FxCurrency>[])
                                if (c.active) c.code,
                            })
                              DropdownMenuItem(value: c, child: Text(c)),
                          ],
                          onChanged: (v) => _pickCurrency(v ?? 'PKR'),
                        ),
                      ),
                      if (_cur != 'PKR')
                        SizedBox(
                          width: 200,
                          child: TextField(
                            key: const ValueKey('journal-roe'),
                            controller: _roe,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'ROE (PKR per 1 $_cur)',
                              helperText: 'Posted in rupees at this rate.',
                              errorText: _rate > 0 ? null : 'Enter the rate',
                            ),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(2023),
                            lastDate:
                                DateTime.now().add(const Duration(days: 30)),
                          );
                          if (picked != null) {
                            setState(() => _date = picked);
                          }
                        },
                        icon: const Icon(Icons.event, size: 16),
                        label: Text(DateFormat('d MMM yyyy').format(_date)),
                      ),
                    ]),
              ),
              const SizedBox(height: AppSpace.md),
              WorkPanel(
                key: const ValueKey('journal-entry-lines'),
                title: '2 · Debit and credit lines',
                subtitle: 'Any number of lines. The two sides must add up '
                    'to the same amount.',
                bodyPadding: EdgeInsets.zero,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, l) in _lines.indexed)
                        lineRow(i, l, wide),
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Wrap(spacing: 8, runSpacing: 8, children: [
                          TextButton.icon(
                            key: const ValueKey('journal-add-debit'),
                            onPressed: () =>
                                setState(() => _lines.add(_JLine())),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add debit line'),
                          ),
                          TextButton.icon(
                            key: const ValueKey('journal-add-credit'),
                            onPressed: () => setState(
                                () => _lines.add(_JLine()..debit = false)),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add credit line'),
                          ),
                        ]),
                      ),
                    ]),
              ),
            ]);

    void postNow() {
      if (canPost && !_saving) _save(accounts);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true):
            postNow,
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): postNow,
      },
      child: Focus(
      autofocus: true,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final side = box.maxWidth >= 1080;
            return ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(AppSpace.md),
                children: [
                  const SectionToolbar(
                    title: 'Compound Journal Entry',
                    subtitle: 'A manual double entry with as many debit '
                        'and credit lines as it needs. It posts only '
                        'when it balances.',
                  ),
                  const SizedBox(height: AppSpace.md),
                  if (side)
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: form(true)),
                          const SizedBox(width: AppSpace.md),
                          SizedBox(width: 320, child: summary),
                        ])
                  else ...[
                    form(box.maxWidth >= 700),
                    const SizedBox(height: AppSpace.md),
                    summary,
                  ],
                ]);
          }),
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
            final balanceChip = canPost
                ? const StatusChip.confirmed('BALANCED')
                : _balanced
                ? const StatusChip.cancelled(
                    'NAME THE PARTY ON EVERY RECEIVABLE OR PAYABLE LINE')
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
                        canPost ? () => _save(accounts) : null,
                    // Ice primary when balanced (the console's
                    // accent grammar); the disabled state is the
                    // theme's, exactly as before.
                    style: FilledButton.styleFrom(
                        backgroundColor: cc.ink800,
                        foregroundColor: cc.onAccent,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 15)),
                    icon: const Icon(Icons.post_add, size: 17),
                    label: const Tooltip(
                        message: 'Ctrl+Enter', child: Text('Post journal')),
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
            return Row(children: [
              _total('DEBITS', _drTotal),
              const SizedBox(width: AppSpace.lg),
              _total('CREDITS', _crTotal),
              const SizedBox(width: AppSpace.lg),
              balanceChip,
              const Spacer(),
              postAction,
            ]);
          }),
        ),
      ],
      ),
      ),
    );
  }

  /// One side's running total in the pinned bar: letterspaced label
  /// over a tabular figure, so the two totals line up digit for digit.
  Widget _total(String label, num value) {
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

/// The customer, agent or vendor of one journal line: type a name, code
/// or phone and choose.
class _LinePartyField extends StatelessWidget {
  const _LinePartyField({
    super.key,
    required this.parties,
    required this.value,
    required this.label,
    required this.onChanged,
  });
  final List<Party> parties;
  final String? value;
  final String label;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = parties.where((p) => p.id == value).firstOrNull;
    return Autocomplete<Party>(
      key: ValueKey(value ?? 'none'),
      initialValue: TextEditingValue(text: chosen?.name ?? ''),
      displayStringForOption: (p) => p.name,
      optionsBuilder: (v) {
        final q = Party.normaliseName(v.text);
        if (q.isEmpty) return parties.take(12);
        final digits = v.text.replaceAll(RegExp(r'[^0-9]'), '');
        return parties.where((p) =>
            p.nameKey.contains(q) ||
            Party.normaliseName(p.code).contains(q) ||
            (digits.length >= 4 && p.phoneKey.contains(digits))).take(30);
      },
      onSelected: (p) => onChanged(p.id),
      fieldViewBuilder: (context, ctl, focus, onSubmit) => TextField(
        controller: ctl,
        focusNode: focus,
        decoration: InputDecoration(
          labelText: label,
          hintText: 'Type a name, code or phone number',
          isDense: true,
          errorText: chosen == null ? 'Choose who this line is for' : null,
        ),
        // Typing past a choice clears it: the line never posts for a
        // party the operator has visibly moved away from.
        onChanged: (t) {
          if (chosen != null && t != chosen.name) onChanged(null);
        },
      ),
    );
  }
}
