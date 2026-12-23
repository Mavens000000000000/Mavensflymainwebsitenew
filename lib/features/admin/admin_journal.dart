import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/doc_numbers.dart';
import '../../data/finance_providers.dart';
import '../../data/fx_api.dart';
import '../../data/import_dedupe.dart';
import '../../data/models/finance_models.dart';
import 'admin_finance.dart' show showPartyDialog, showVoucherDetail;
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/posting_ui.dart';
import 'widgets/search_picker.dart';
import 'widgets/unsaved_work.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Journal Voucher — the general adjustment entry (owner, 20 Dec 05:10):
/// vendor payment, refund, loss, any adjustment. Bank is one option,
/// never compulsory; either side may be any account in the chart.
///
/// Open general voucher (owner correction, 20 Dec 05:38): no sub-head
/// to choose first, no receivable/agent concept on the form. One
/// search over every account — clients, travel agents, vendors, bank,
/// cash, loss, expense, the whole chart. Whatever is chosen, the
/// backend links it to its own sub-head: a party line posts to that
/// party's sub-head with its partyId, so the party subledger, the
/// control account and the trial balance all move together and
/// reconcile, without the operator ever walking the chart.
///
/// Double entry is an invariant, not a report: the voucher posts only
/// when debits equal credits, in one atomic batch, through the system
/// Journal Clearing account (nets to zero per entry) so every existing
/// ledger keeps working untouched. Posted journals are never edited —
/// void/reverse for the audit trail. Narration is compulsory, a
/// reference and one supporting attachment ride with the entry, and
/// every line names who posted it.
/// ─────────────────────────────────────────────────────────────────────────

/// One resolved journal line, ready to post.
typedef JournalLineSpec = ({
  String accountId,
  String? partyId,
  bool debit,
  num amount,

  /// PKR entry only (owner, 22 Dec): also show this line in a
  /// foreign currency at this rate of exchange (PKR per 1 unit).
  /// 'PKR' = rupees only. The amount stays the actual rupees; the
  /// foreign figure is PKR / ROE, saved with the entry so the
  /// statement comes out in either currency.
  String showCurrency,
  double showRate,
});



/// A control account must name its subledger party, or the control
/// balance and the party ledgers can never reconcile.
bool journalNeedsParty(String? accountId) =>
    accountId != null &&
    (isReceivableControl(accountId) || isPayableControl(accountId));




/// One choice in the open account search: a party (client, travel
/// agent, vendor) or a chart account (bank, cash, loss, expense…).
/// [accountId] is where the line posts — for a party, their own
/// sub-head, resolved here in the backend mapping; the operator only
/// ever picks the account by name. Control accounts themselves are
/// never offered: the parties filed under them are the accounts.
typedef JournalAccountOption = ({
  String accountId,
  String? partyId,
  String name,
  String detail,
  String search,
});

List<JournalAccountOption> journalAccountOptions(
    List<FinAccount> accounts, List<Party> parties) {
  return [
    for (final p in parties)
      if (p.enabled)
        (
          accountId: subHeadIdOf(p),
          partyId: p.id,
          name: p.name,
          // Info only, no receivable/agent concept on the form:
          // the sub-head link stays in the backend mapping.
          detail: [
            Party.labelFor(p.type),
            if (p.code.isNotEmpty) p.code,
          ].join(' · '),
          search: '${p.name} ${p.code} ${p.phone} ${Party.labelFor(p.type)}',
        ),
    for (final a in accounts)
      if (a.enabled &&
          a.name != 'Journal Clearing' &&
          !journalNeedsParty(a.id))
        (
          accountId: a.id,
          partyId: null,
          name: a.name,
          detail: [
            if (a.group.trim().isNotEmpty) a.group.trim(),
            a.type.label,
          ].join(' · '),
          search: '${a.name} ${a.group} ${a.type.label} ${a.id}',
        ),
  ];
}

/// Type-to-search over the open list: every word must match the
/// account's name, code, phone, head or type.
List<JournalAccountOption> journalSearchAccounts(
    List<JournalAccountOption> options, String query) {
  final q = Party.normaliseName(query);
  if (q.isEmpty) return options.take(12).toList();
  final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
  return options.where((o) {
    if (Party.normaliseName(o.search).contains(q)) return true;
    return digits.length >= 4 &&
        o.search.replaceAll(RegExp(r'[^0-9]'), '').contains(digits);
  }).take(30).toList();
}

/// Balanced means equal, positive, and at least one line each side.
bool journalBalanced(List<JournalLineSpec> lines) {
  num dr = 0, cr = 0;
  for (final l in lines) {
    if (l.amount <= 0 || l.accountId.isEmpty) return false;
    if (l.showCurrency != 'PKR' && l.showRate <= 0) return false;
    if (journalNeedsParty(l.accountId) &&
        (l.partyId == null || l.partyId!.isEmpty)) {
      return false;
    }
    l.debit ? dr += l.amount : cr += l.amount;
  }
  return dr > 0 && money2(dr) == money2(cr);
}

/// The database's own check of a saved pair, with the same arithmetic
/// as its rule (firestore.rules, fxAgrees): the rupees lie within one
/// rupee of the foreign amount times the rate, and both are above zero.
/// The database refuses a pair that fails under the same error as a
/// closed month or a missing right, which names nothing, so the screens
/// test it here first and name the line.
bool fxAgrees(num amountPkr, num amountFx, num fxRate) =>
    amountFx > 0 &&
    fxRate > 0 &&
    amountPkr >= amountFx * fxRate - 1 &&
    amountPkr <= amountFx * fxRate + 1;

/// The first row of a journal the database would refuse for its saved
/// pair, and why, in the operator's words; null when every row agrees.
/// A whole-rupee amount shown in a foreign currency is read back as a
/// two-decimal amount times the rate, which at a high rate (USD at 278.5)
/// can land more than a rupee away from the rupees typed.
({int line, String message})? journalFxFault(List<FinTxn> rows) {
  for (final (i, r) in rows.indexed) {
    if (r.currency == 'PKR' || fxAgrees(r.amountPkr, r.amountFx, r.fxRate)) {
      continue;
    }
    return (
      line: i + 1,
      message: 'Line ${i + 1}: PKR ${MoneyFormat().format(r.amountPkr)} at '
          '${fxRateText(r.fxRate)} cannot be written as a two-decimal '
          '${r.currency} amount; round the rupees or the rate.',
    );
  }
  return null;
}

/// The ledger rows one journal voucher writes: one FinTxn per line
/// against Journal Clearing, partyId on control lines, narration +
/// party + sub-head + reference in the description every statement
/// shows. Foreign-currency lines keep currency/rate/amount; rupees
/// are authoritative and a rounding paisa lands on the lighter side
/// so the entry balances in rupees too. A PKR line the operator also
/// shows in a foreign currency keeps its actual rupees untouched
/// and saves currency/ROE/foreign amount (PKR / ROE) beside them,
/// so the same entry reads in rupees or in riyals on a statement.
List<FinTxn> buildJournalTxns({
  required List<JournalLineSpec> lines,
  required String clearingId,
  required DateTime date,
  required String narration,
  required String refNo,
  String reference = '',
  String currency = 'PKR',
  double rate = 1,
  required bool approved,
  required String createdBy,
  Map<String, String> accountNames = const {},
  Map<String, String> partyNames = const {},
  String? attachmentData,
  String attachmentName = '',
}) {
  num toPkr(num v) => currency == 'PKR' ? v : money2(v * rate);
  final pkr = [for (final l in lines) toPkr(l.amount)];
  if (currency != 'PKR') {
    num dr = 0, cr = 0;
    for (var i = 0; i < lines.length; i++) {
      lines[i].debit ? dr += pkr[i] : cr += pkr[i];
    }
    final i = lines.lastIndexWhere((l) => l.debit == (dr < cr));
    if (i >= 0) pkr[i] = money2(pkr[i] + (dr - cr).abs());
  }
  // Per line, what is saved beside the rupees: a foreign-currency
  // entry as before, or a PKR line also shown in a foreign currency.
  ({String currency, double rate, num fx}) savedFx(JournalLineSpec l) {
    if (currency != 'PKR') {
      return (currency: currency, rate: rate, fx: l.amount);
    }
    if (l.showCurrency != 'PKR' && l.showRate > 0) {
      return (
        currency: l.showCurrency,
        rate: l.showRate,
        fx: fxFromPkr(l.amount, l.showRate) ?? 0,
      );
    }
    return (currency: 'PKR', rate: 1, fx: 0);
  }

  return [
    for (final (i, l) in lines.indexed)
      FinTxn(
        voucher: VoucherType.journal,
        date: date,
        debitAccountId: l.debit ? l.accountId : clearingId,
        creditAccountId: l.debit ? clearingId : l.accountId,
        amountPkr: pkr[i],
        partyId: l.partyId,
        currency: savedFx(l).currency,
        fxRate: savedFx(l).rate,
        amountFx: savedFx(l).fx,
        description: [
          narration.trim(),
          if (l.partyId != null && (partyNames[l.partyId] ?? '').isNotEmpty)
            '${partyNames[l.partyId]}'
                '${(accountNames[l.accountId] ?? '').isEmpty ? '' : ' (${accountNames[l.accountId]})'}',
          if (currency == 'PKR' && savedFx(l).currency != 'PKR')
            'PKR ${MoneyFormat().format(l.amount)} = '
                '${savedFx(l).currency} ${MoneyFormat().format(savedFx(l).fx)} '
                'at ROE ${fxRateText(savedFx(l).rate)}',
          if (reference.trim().isNotEmpty) 'Ref ${reference.trim()}',
          '(compound $refNo)',
        ].join(' — '),
        refNo: refNo,
        approved: approved,
        createdBy: createdBy,
        // One supporting document for the voucher, on its first line;
        // copying the bytes onto every line would bloat the stream
        // the whole console reads.
        attachmentData: i == 0 ? attachmentData : null,
        attachmentName: i == 0 ? attachmentName : '',
      ),
  ];
}

class _JLine {
  String? accountId;
  String? partyId;

  /// What the operator picked, by name — kept on the line so a just
  /// created account shows at once, before the stream catches up.
  String? label;
  String? detail;
  bool debit = true;
  final amount = TextEditingController();

  /// Also show this PKR line in this currency at [roe] (owner,
  /// 22 Dec). 'PKR' = rupees only. The rate follows the rule of the
  /// voucher's own rate: the daily rate of the voucher's date, refilled
  /// when the date changes, and a reason on record when another one is
  /// typed.
  String showCur = 'PKR';
  final roe = TextEditingController();
  final roeReason = TextEditingController();

  /// The daily rate of the voucher's date for [showCur]; null while it
  /// loads or when the server could not be asked.
  FxStamp? stamp;
  bool roeTouched = false;

  /// The server asked for a reason the line had not shown.
  bool reasonDemanded = false;

  /// The daily rate is on its way: Post waits for it.
  bool rateLoading = false;

  /// Counts the times a rate was asked for: only the last answer counts.
  int rateAsks = 0;
  double get showRate =>
      showCur == 'PKR' ? 1 : (parseRateInput(roe.text).value ?? 0);
  num? get showFx => fxFromPkr(value, showRate);

  /// Not the daily rate, or there is none to compare with: it goes on
  /// record on the server with the number.
  bool get rateChanged {
    final s = stamp;
    return s == null || s.missing || showRate != s.value;
  }

  bool get needsReason =>
      showCur != 'PKR' &&
      (reasonDemanded ||
          fxRateNeedsReason(
            rate: showRate,
            stampLoaded: stamp != null,
            stampMissing: stamp?.missing ?? false,
            stampValue: stamp?.value ?? 0,
          ));
  void dispose() {
    amount.dispose();
    roe.dispose();
    roeReason.dispose();
  }

  /// The one shared money parser. An unusable amount reads as 0,
  /// which keeps the entry unbalanced and Post disabled, while the
  /// MoneyField shows WHY inline on the offending line.
  num get value => parseMoneyInput(amount.text).value ?? 0;
}

/// True when [stored], the rows a journal number already has in the
/// ledger, are exactly [mine]: the same accounts, sides, parties, rupees
/// and day. A retry of a post that went through is then "posted"; a
/// changed retry, or somebody else's number, is not.
bool sameJournalRows(List<FinTxn> stored, List<FinTxn> mine) {
  List<String> keys(List<FinTxn> rows) => [
        for (final t in rows)
          '${t.debitAccountId}|${t.creditAccountId}|${t.partyId ?? ''}|'
              '${money2(t.amountPkr)}|'
              '${DateFormat('yyyy-MM-dd').format(t.date.toLocal())}',
      ]..sort();
  final a = keys(stored), b = keys(mine);
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Makes the number of a new journal. A provider only so that a test can
/// hand two people the same one; the console always uses [docNumber].
final journalNumberProvider = Provider<String Function(DateTime)>(
    (ref) => (date) => docNumber('JV', on: date));

/// The database itself said no, so nothing of the entry is in the ledger.
/// After any other failure (the line went dead, no answer came) it may be.
bool journalRefused(Object e) =>
    e is FirebaseException &&
    const {
      'permission-denied', 'invalid-argument', 'failed-precondition',
      'not-found', 'already-exists', 'out-of-range', 'unimplemented', //
    }.contains(e.code);

class JournalEntryScreen extends ConsumerStatefulWidget {
  const JournalEntryScreen(
      {super.key, this.inWindow = false, this.crossBeside = 0});

  /// Shown in a window (New Voucher > Journal). Leaving it then asks
  /// first when something is typed, and waits while a post is on its
  /// way: a post nobody sees land is entered a second time.
  final bool inWindow;

  /// Width the list leaves free at its right edge, for the cross of a
  /// window too low to give it a strip above the form.
  final double crossBeside;

  @override
  ConsumerState<JournalEntryScreen> createState() =>
      _JournalEntryScreenState();
}

class _JournalEntryScreenState extends ConsumerState<JournalEntryScreen> {
  final _description = TextEditingController();
  final _reference = TextEditingController();
  final _scroll = ScrollController();
  DateTime _date = DateTime.now();
  final List<_JLine> _lines = [_JLine(), _JLine()..debit = false];
  bool _saving = false;
  String? _savedRef;

  /// Vouchers posted in this sitting, oldest first (owner, 22 Dec):
  /// the posted card walks Back/Forward through them, any of them
  /// opens in the entry window, and Add another keeps the chain going.
  final List<PostedVoucher> _postedChain = [];
  int _chainIndex = -1;

  /// The first ledger row of every voucher of this sitting, by number:
  /// what the card's Open hands to the entry window without a look-up.
  final Map<String, FinTxn> _postedRows = {};

  /// The card's picture of a posted voucher, from the rows the ledger
  /// holds under its number, not from the form: what it says is what was
  /// written. A number already in the chain only moves the index; a
  /// colliding number never gets here, the form refuses it first.
  void _rememberPosted(String ref, List<FinTxn> rows,
      {required String clearingId,
      required String cur,
      required String narration,
      required Map<String, String> accountNames,
      required Map<String, String> partyNames}) {
    final at = _postedChain.indexWhere((v) => v.ref == ref);
    if (at >= 0) {
      _chainIndex = at;
      return;
    }
    final fmt = MoneyFormat();
    String words(FinTxn r) {
      final debit = r.debitAccountId != clearingId;
      final account = debit ? r.debitAccountId : r.creditAccountId;
      final where = partyNames[r.partyId] ?? accountNames[account] ?? account;
      final money = cur != 'PKR'
          ? '$cur ${fmt.format(r.amountFx)} = PKR ${fmt.format(r.amountPkr)}'
          : r.currency == 'PKR'
              ? 'PKR ${fmt.format(r.amountPkr)}'
              : 'PKR ${fmt.format(r.amountPkr)} = ${r.currency} '
                  '${fmt.format(r.amountFx)} at ROE ${fxRateText(r.fxRate)}';
      return '${debit ? 'Dr' : 'Cr'} $where — $money';
    }

    // Each line is one row against Journal Clearing: the total is one
    // side of the entry.
    final debits = rows.where((r) => r.debitAccountId != clearingId);
    final total = cur != 'PKR'
        ? '$cur ${fmt.format(debits.fold<num>(0, (s, r) => s + r.amountFx))}'
        : 'PKR ${fmt.format(debits.fold<num>(0, (s, r) => s + r.amountPkr))}';
    _postedChain.add((
      ref: ref,
      narration: narration,
      lines: [for (final r in rows) words(r)],
      total: total,
    ));
    _chainIndex = _postedChain.length - 1;
  }
  String? _attachmentData;
  String _attachmentName = '';

  /// Minted once per entry form, cleared on reset: a retry reuses the
  /// reference, so an entry an earlier attempt already posted is
  /// recognised instead of posted twice.
  String? _refNo;

  /// The end of every row's id, minted together with the number. Two
  /// people can draw one number in the same second; without this the
  /// later entry was written over the rows of the first, and both were
  /// told "posted".
  String _rowKey = '';

  /// The question before posting is open. Two presses in one moment used
  /// to open two, and the second was answered while the first entry was
  /// still on its way.
  bool _asking = false;

  /// The last try ended without a clear answer: the entry may be in the
  /// ledger although this form is still open.
  bool _unsure = false;

  String _cur = 'PKR';
  final _roe = TextEditingController();
  double get _rate =>
      _cur == 'PKR' ? 1 : (parseRateInput(_roe.text).value ?? 0);
  num _toPkr(num v) => _cur == 'PKR' ? v : money2(v * _rate);

  // The daily rate of the voucher's own date, and why another one was
  // used: the rule of every other voucher (owner, 19 Dec: anyone may
  // type a rate of their own, with a reason that is kept on record).
  FxStamp? _stamp;
  final _roeReason = TextEditingController();
  bool _roeTouched = false;

  /// The server asked for a reason the form had not shown.
  bool _reasonDemanded = false;

  /// The daily rate of the date chosen is on its way. Post stays off until
  /// it is here: the rate of another day must not get into the books.
  bool _rateLoading = false;

  /// Counts the times a rate was asked for: only the last answer counts.
  int _rateAsks = 0;

  String get _fxDay => DateFormat('yyyy-MM-dd').format(_date);

  /// The day in words beside the rate, short: the date button next to it
  /// shows it whole.
  String get _dayWords =>
      DateFormat(_date.year == DateTime.now().year ? 'd MMM' : 'd MMM yyyy')
          .format(_date);

  /// Why the rate box cannot be used, under it; null when it can.
  String? get _rateProblem => _rateLoading || _rate > 0
      ? null
      : parseRateInput(_roe.text).error ??
          (_stamp == null
              ? 'The daily rate did not load. Enter the rate.'
              : _stamp!.missing
                  ? 'No daily rate for $_dayWords. Enter the rate.'
                  : 'Enter the rate');

  bool get _rateChanged {
    final s = _stamp;
    return s == null || s.missing || _rate != s.value;
  }

  bool get _needsReason =>
      _cur != 'PKR' &&
      (_reasonDemanded ||
          fxRateNeedsReason(
            rate: _rate,
            stampLoaded: _stamp != null,
            stampMissing: _stamp?.missing ?? false,
            stampValue: _stamp?.value ?? 0,
          ));

  Future<void> _pickCurrency(String c) async {
    setState(() {
      _cur = c;
      _roeTouched = false;
      _roeReason.clear();
    });
    await _loadRate();
  }

  /// Fills the rate box with the daily rate of the date chosen. The rate
  /// of the day before the change goes at once, also from the box unless
  /// it was typed by hand: until 22 Dec it stayed while the server was
  /// asked, named "daily rate" of the new day, and could be posted.
  Future<void> _loadRate() async {
    final ask = ++_rateAsks;
    setState(() {
      _stamp = null;
      _reasonDemanded = false;
      _rateLoading = _cur != 'PKR';
      if (!_roeTouched) _roe.clear();
    });
    if (_cur == 'PKR') return;
    FxStamp? got;
    try {
      got = await ref.read(fxApiProvider).rate(_cur, date: _fxDay);
    } catch (_) {
      // No daily rate: the operator types one.
    }
    if (!mounted || ask != _rateAsks) return;
    setState(() {
      _rateLoading = false;
      _stamp = got;
      if (_roeTouched) return;
      _roe.text = got != null && !got.missing && got.value > 0 ? got.rate : '';
    });
  }

  @override
  void initState() {
    super.initState();
    // On the page itself the console asks before it goes elsewhere; the
    // window has its own question.
    if (!widget.inWindow) holdTypedWork(this, () => _typed);
  }

  @override
  void dispose() {
    releaseTypedWork(this);
    _roe.dispose();
    _roeReason.dispose();
    _description.dispose();
    _reference.dispose();
    _scroll.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  num get _drTotal =>
      money2(_lines.where((l) => l.debit).fold<num>(0, (s, l) => s + l.value));
  num get _crTotal => money2(
      _lines.where((l) => !l.debit).fold<num>(0, (s, l) => s + l.value));

  Party? _partyOf(_JLine l, List<Party> parties) {
    for (final p in parties) {
      if (p.id == l.partyId) return p;
    }
    return null;
  }

  List<JournalLineSpec> _specs(List<Party> parties) => [
        for (final l in _lines)
          (
            accountId: l.accountId ?? '',
            partyId: l.partyId,
            debit: l.debit,
            amount: l.value,
            showCurrency: _cur == 'PKR' ? l.showCur : 'PKR',
            showRate: _cur == 'PKR' ? l.showRate : 1,
          ),
      ];

  /// Pick a line's show-in currency: the daily rate of the voucher's
  /// date fills in through the same loader as the voucher's own rate,
  /// and the operator can type over it.
  Future<void> _pickShowCurrency(_JLine l, String c) async {
    setState(() {
      l.showCur = c;
      l.roeTouched = false;
      l.roeReason.clear();
    });
    await _loadLineRate(l);
  }

  /// The line's daily rate for the date chosen, as [_loadRate] does for
  /// the voucher's: the old rate goes at once unless it was typed by
  /// hand, Post waits until the answer is here, only the last answer
  /// counts. Until 22 Dec the line asked once, for the date at the moment
  /// of the pick, and kept that rate through every change of date.
  Future<void> _loadLineRate(_JLine l) async {
    final ask = ++l.rateAsks;
    setState(() {
      l.stamp = null;
      l.reasonDemanded = false;
      l.rateLoading = l.showCur != 'PKR';
      if (!l.roeTouched) l.roe.clear();
    });
    if (l.showCur == 'PKR') return;
    FxStamp? got;
    try {
      got = await ref.read(fxApiProvider).rate(l.showCur, date: _fxDay);
    } catch (_) {
      // No daily rate: the operator types the ROE.
    }
    // The line may be gone, or the form reset, meanwhile.
    if (!mounted || ask != l.rateAsks || !_lines.contains(l)) return;
    setState(() {
      l.rateLoading = false;
      l.stamp = got;
      if (l.roeTouched) return;
      l.roe.text = got != null && !got.missing && got.value > 0 ? got.rate : '';
    });
  }

  /// The date changed: every rate on the form follows it.
  Future<void> _loadRates() => Future.wait([
        _loadRate(),
        for (final l in _lines)
          if (l.showCur != 'PKR') _loadLineRate(l),
      ]);

  bool _isBalanced(List<Party> parties) =>
      _rate > 0 &&
      !_rateLoading &&
      !_lines.any((l) => l.rateLoading) &&
      journalBalanced(_specs(parties));

  String _rs(num v) => '$_cur ${MoneyFormat().format(v)}';

  /// The one clearing account. Until 22 Dec this was looked up in the
  /// list the form offers, from which it is left out, so it was never
  /// found and every journal made another "Journal Clearing". Several
  /// exist by now: everybody uses the same one, the first by id.
  String? _existingClearingId(List<FinAccount> accounts) {
    final found = [
      for (final a in accounts)
        if (a.name == 'Journal Clearing') a,
    ]..sort((a, b) => a.enabled == b.enabled
        ? a.id.compareTo(b.id)
        : (a.enabled ? -1 : 1));
    return found.isEmpty ? null : found.first.id;
  }

  /// Something is typed that a close would throw away.
  bool get _typed =>
      _savedRef == null &&
      (_description.text.trim().isNotEmpty ||
          _reference.text.trim().isNotEmpty ||
          _attachmentData != null ||
          _lines.any((l) =>
              l.accountId != null || l.amount.text.trim().isNotEmpty));

  Future<void> _leave() async {
    if (_saving) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('This entry is being posted. Wait until it says '
              'posted, and do not enter it again.')));
      return;
    }
    final sure = await confirmDialog(context,
        title: _unsure ? 'Close this window?' : 'Close without posting?',
        message: _unsure
            ? 'We could not confirm this entry. It may be in the ledger '
                'already. Cancel and press Post again: it will not be '
                'entered twice.'
            : 'This journal is not posted. What you typed will be lost.',
        confirmLabel: _unsure ? 'Close anyway' : 'Close without posting');
    if (sure && mounted) Navigator.of(context).pop();
  }

  Future<void> _attach() async {
    const typeGroup = XTypeGroup(
        label: 'Images & PDF',
        extensions: ['png', 'jpg', 'jpeg', 'webp', 'pdf']);
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 600 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: const Text('File too large (max 600 KB).')));
      return;
    }
    final mime = file.name.toLowerCase().endsWith('.pdf')
        ? 'application/pdf'
        : file.name.toLowerCase().endsWith('.png')
            ? 'image/png'
            : 'image/jpeg';
    setState(() {
      _attachmentData = 'data:$mime;base64,${base64Encode(bytes)}';
      _attachmentName = file.name;
    });
  }

  /// A new account, without leaving the voucher — name it, say its
  /// type and head once here at creation, and it is chosen on the
  /// line at once. The head is filing, never a step on the form.
  Future<void> _newAccount(_JLine line) async {
    final name = TextEditingController();
    final group = TextEditingController();
    var type = AccountType.expense;
    var isCash = false;
    String? nameError;
    var saving = false;
    try {
      await showDialog<void>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => PopScope(
            canPop: !saving,
            child: AlertDialog(
              title: const Text('New account'),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: dialogWidth(context, 420),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                      key: const ValueKey('journal-new-account-name'),
                      controller: name,
                      decoration: InputDecoration(
                          labelText: 'Account name *',
                          errorText: nameError),
                    ),
                    const SizedBox(height: AppSpace.smd),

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
                      const SizedBox(height: AppSpace.smd),
                      TextField(
                        controller: group,
                        decoration: const InputDecoration(
                            labelText: 'Head / sub-head',
                            helperText: 'Existing head, or type a new '
                                'one to create it.'),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Row(children: [
                        Expanded(
                            child: Text('Cash or bank account',
                                style: AppType.bodySmall())),
                        Switch(
                          value: isCash,
                          activeThumbColor: cc.gold600,
                          onChanged: (v) =>
                              setDialogState(() => isCash = v),
                        ),
                      ]),
                  ]),
                ),
              ),
              actions: [
                TextButton(
                    onPressed:
                        saving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel')),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (name.text.trim().isEmpty) {
                            setDialogState(() => nameError =
                                'Enter the account name.');
                            return;
                          }
                          setDialogState(() => saving = true);
                          final ts =
                              DateTime.now().millisecondsSinceEpoch;
                          final id = 'acct_$ts';
                          final head = group.text.trim();
                          try {
                            await ref.read(adminRepoProvider).saveDoc(
                                'finAccounts',
                                id,
                                FinAccount(
                                  name: name.text.trim(),
                                  type: type,
                                  group: head,
                                  isCash: isCash,
                                  order: 99,
                                ).toMap(),
                                logAs:
                                    'Account "${name.text.trim()}"');
                          } catch (e) {
                            if (context.mounted) {
                              setDialogState(() {
                                saving = false;
                                nameError = 'Could not save: $e';
                              });
                            }
                            return;
                          }
                          if (!mounted) return;
                          setState(() {
                            line.accountId = id;
                            line.partyId = null;
                            line.label = name.text.trim();
                            line.detail = [
                              if (head.isNotEmpty) head,
                              type.label,
                            ].join(' · ');
                          });
                          if (context.mounted) {
                            Navigator.pop(context);
                          }
                        },
                  child: Text(saving ? 'Saving…' : 'Save account'),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      // After the dialog's exit animation, or its fields rebuild
      // against disposed controllers.
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        name.dispose();
        group.dispose();
      });
    }
  }

  Future<void> _newParty(_JLine line) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('New account for'),
        children: [
          for (final t in const ['customer', 'agent', 'vendor'])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, t),
              child: Text(Party.labelFor(t)),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final id = await showPartyDialog(context, ref, null,
        forceType: picked);
    if (id != null && id.isNotEmpty && mounted) {
      // The party stream names it in a moment; until then the line
      // shows the account as chosen, and the sub-head resolves from
      // the party record when the voucher posts.
      setState(() {
        line.partyId = id;
        line.accountId = switch (picked) {
          'vendor' => kVendorsSubHeadId,
          'agent' => kAgentsSubHeadId,
          _ => kCustomersSubHeadId,
        };
        line.label = 'New ${Party.labelFor(picked).toLowerCase()} account';
        line.detail = Party.labelFor(picked);
      });
    }
  }

  Future<void> _save(
      List<FinAccount> accounts, List<Party> parties) async {
    // As the form is now, not as it was when the button was drawn; and two
    // presses in one moment are one question.
    if (_asking || _saving || !_isBalanced(parties)) return;
    if (_lines.length > 490) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: const Text('This voucher has too many lines for one '
              'atomic posting (about 490). Split it into two journal '
              'vouchers.')));
      return;
    }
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
    if (_cur != 'PKR' &&
        _stamp != null &&
        !_stamp!.missing &&
        _rateChanged &&
        _roeReason.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: Text('This rate is not the daily rate of $_dayWords '
              '(${_stamp!.rate}). Write the reason in the box under the '
              'rate.')));
      return;
    }
    // The same rule for every line shown in another currency.
    for (final (i, l) in _lines.indexed) {
      if (_cur != 'PKR' || l.showCur == 'PKR') continue;
      final s = l.stamp;
      if (s != null &&
          !s.missing &&
          l.showRate != s.value &&
          l.roeReason.text.trim().length < 3) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text('Line ${i + 1}: this rate is not the daily rate '
                'of $_dayWords (${s.rate}). Write the reason in the box '
                'under the rate.')));
        return;
      }
    }
    final accountNames = {for (final a in accounts) a.id: a.name};
    final partyNames = {for (final p in parties) p.id: p.name};
    // For the card: a party made on the form is named by the form until
    // the party stream has it.
    final cardNames = {
      for (final l in _lines)
        if (l.partyId != null && l.label != null) l.partyId!: l.label!,
      ...partyNames,
    };
    final narration = _description.text.trim();
    String lineWords(_JLine l) {
      final party = _partyOf(l, parties);
      final where = party?.name ??
          l.label ??
          accountNames[l.accountId] ??
          '';
      final fx = _cur == 'PKR' && l.showCur != 'PKR' && l.showFx != null
          ? ' = ${l.showCur} ${MoneyFormat().format(l.showFx!)} '
              'at ROE ${l.roe.text.trim()}'
          : '';
      return '${l.debit ? 'Dr' : 'Cr'} $where — ${_rs(l.value)}$fx';
    }

    // What the question names is what is posted, so it is read once, here.
    final cur = _cur, rate = _rate, roe = _roe.text.trim();
    final date = _date, day = _fxDay, lines = _specs(parties);
    final ownRate = cur != 'PKR' && _rateChanged;
    // The rates of this form's own that go on record with the number: the
    // voucher's, and each line's shown in another currency, one call per
    // distinct currency and rate (the server stamps one rate per call).
    final stamps = <String,
        ({String currency, String rate, String reason, List<int> lines})>{};
    if (ownRate) {
      stamps['$cur $roe'] = (
        currency: cur,
        rate: roe,
        reason: _roeReason.text.trim(),
        lines: const [],
      );
    }
    if (cur == 'PKR') {
      for (final (i, l) in _lines.indexed) {
        if (l.showCur == 'PKR' || !l.rateChanged) continue;
        final typed = l.roe.text.trim();
        final before = stamps['${l.showCur} $typed'];
        stamps['${l.showCur} $typed'] = (
          currency: l.showCur,
          rate: typed,
          reason: (before?.reason ?? '').isNotEmpty
              ? before!.reason
              : l.roeReason.text.trim(),
          lines: [...?before?.lines, i],
        );
      }
    }
    // The database tests every saved pair (rupees within a rupee of the
    // foreign amount times the rate) and refuses the whole batch under a
    // permissions error that names nothing. The same test runs here first
    // and names the line, before anyone is asked to confirm.
    final fault = journalFxFault(buildJournalTxns(
      lines: lines,
      clearingId: 'journal_clearing',
      date: date,
      narration: _description.text,
      refNo: '',
      currency: cur,
      rate: rate,
      approved: false,
      createdBy: '',
    ));
    if (fault != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: Text('Nothing was posted. ${fault.message}')));
      return;
    }
    _asking = true;
    final sure = await confirmDialog(context,
        title: 'Post this journal voucher?',
        // The total and the rate come first: the rupee total stands
        // nowhere else, and on a phone a long question ends below the edge.
        message: '${_rs(_drTotal)} balanced'
            '${cur == 'PKR' ? '' : ' = PKR ${MoneyFormat().format(_toPkr(_drTotal))} at $roe per $cur 1'}.\n\n'
            '${_lines.map(lineWords).join('\n')}\n\n'
            'Posted entries can be voided/reversed for the audit '
            'trail, never edited.',
        confirmLabel: 'Post journal',
        destructive: false);
    _asking = false;
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    // Handed to the database: from there on an error alone does not say
    // that nothing is in the ledger.
    var sent = false;
    // The rows as written, kept for the refusal's words.
    var rows = const <FinTxn>[];
    try {
      final db = FirebaseFirestore.instance;
      final txns = db.collection('finTxns');
      if (_refNo == null) {
        _refNo = ref.read(journalNumberProvider)(date);
        _rowKey = txns.doc().id;
      }
      final refNo = _refNo!;
      final canApprove = ref.read(finPermsProvider).can('approve');
      final batch = db.batch();
      final existingClearing = _existingClearingId(
          ref.read(finAccountsProvider).value ?? const <FinAccount>[]);
      // A fixed id for the first one: two people posting the first journal
      // at once make one account, not two, and the chain's later posts
      // land on the same one before the chart stream has caught up.
      final clearingId = existingClearing ?? 'journal_clearing';
      if (existingClearing == null) {
        batch.set(
            db.collection('finAccounts').doc(clearingId),
            const FinAccount(
              name: 'Journal Clearing',
              type: AccountType.equity,
              group: 'System',
              notes: 'System account: nets to zero across every '
                  'compound journal entry. Do not post to it '
                  'directly.',
            ).toMap());
      }
      rows = buildJournalTxns(
        lines: lines,
        clearingId: clearingId,
        date: date,
        narration: _description.text,
        refNo: refNo,
        reference: _reference.text,
        currency: cur,
        rate: rate,
        approved: canApprove,
        createdBy: ref.read(finPermsProvider).email,
        accountNames: accountNames,
        partyNames: partyNames,
        attachmentName: _attachmentName,
      );
      // The number is already in the ledger: this very entry (an earlier
      // try of this form went through), or another one. Only the first is
      // "posted"; the row key tells them apart.
      final held = await txns
          .where('refNo', isEqualTo: refNo)
          .where('voucher', isEqualTo: VoucherType.journal.name)
          .get();
      _unsure = false;
      if (held.docs.isNotEmpty) {
        final mine = [
          for (final d in held.docs)
            if (d.id.endsWith(_rowKey)) FinTxn.fromMap(d.id, d.data()),
        ];
        if (sameJournalRows(mine, rows)) {
          // This form's own earlier try went through: posted, and in the
          // chain of this sitting.
          if (mounted) {
            setState(() {
              _postedRows[refNo] =
                  (mine..sort((a, b) => a.id.compareTo(b.id))).first;
              _rememberPosted(refNo, mine,
                  clearingId: clearingId,
                  cur: cur,
                  narration: narration,
                  accountNames: accountNames,
                  partyNames: cardNames);
              _savedRef = refNo;
            });
          }
          return;
        }
        _refNo = null;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              backgroundColor: cc.error,
              content: Text('Nothing was posted: $refNo is already in the '
                  'ledger with other lines, amounts or date. Look at it in '
                  'Vouchers. If this is a different entry, press Post '
                  'again and it gets its own number.')));
        }
        return;
      }
      // Only now the rates go on record: not for an entry that is in the
      // ledger already, nor under somebody else's number. The voucher's
      // rate under the number itself, a line's under the number and its
      // line(s).
      for (final s in stamps.values) {
        final at = s.lines.map((i) => 'L${i + 1}');
        try {
          await ref.read(fxApiProvider).apply(s.currency,
              date: day,
              rate: s.rate,
              reason: s.reason,
              document: s.lines.isEmpty ? refNo : '$refNo-${at.join('-')}');
        } on FxFailure catch (e) {
          if (mounted) {
            if (e.message.contains('why the rate')) {
              if (s.lines.isEmpty) _reasonDemanded = true;
              for (final i in s.lines) {
                if (i < _lines.length) _lines[i].reasonDemanded = true;
              }
            }
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                backgroundColor: cc.error,
                content: Text('Nothing was posted. '
                    '${s.lines.isEmpty ? '' : 'Line ${s.lines.map((i) => i + 1).join(', ')}: '}'
                    '${e.message}')));
          }
          return;
        } catch (_) {
          // No server to ask (offline test bench): the form's own check
          // stands.
        }
      }
      FinTxn? first;
      for (final (i, txn) in rows.indexed) {
        // The row's id comes from its number, its line and this form's own
        // key: a retry writes the same rows, never a second set, and
        // nobody else's form can write over them.
        final line = autoVoucherDocId('$refNo-L${i + 1}', VoucherType.journal);
        final row = txns.doc('$line-$_rowKey');
        batch.set(row, txn.toMap());
        if (i == 0) first = FinTxn.fromMap(row.id, txn.toMap());
        // The paper lies beside the row, as for every other voucher: on
        // the row itself every screen that lists vouchers would load it.
        if (i == 0 && _attachmentData != null) {
          batch.set(row.collection('blob').doc('main'),
              {'data': _attachmentData, 'name': _attachmentName});
        }
      }
      // COMMIT POINT: once the batch lands the entry is in the
      // ledger; nothing after it may report total failure.
      sent = true;
      await batch.commit();
      String? postCommitNote;
      try {
        await ref.read(adminRepoProvider).logChange(
            action: 'journal',
            summary: 'Journal voucher $refNo posted '
                '(${_lines.length} lines${canApprove ? '' : ', awaiting approval'})');
      } catch (_) {
        postCommitNote = 'Journal $refNo posted. The audit note '
            'could not be saved — do not post it again.';
      }
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        setState(() {
          if (first != null) _postedRows[refNo] = first;
          _rememberPosted(refNo, rows,
              clearingId: clearingId,
              cur: cur,
              narration: narration,
              accountNames: accountNames,
              partyNames: cardNames);
          _savedRef = refNo;
        });
      }
      if (postCommitNote != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(postCommitNote)));
      }
    } catch (e) {
      if (sent) _unsure = !journalRefused(e);
      if (mounted) {
        final denied = e.toString().contains('permission-denied');
        // The rules refuse a saved pair they cannot reconcile under the
        // same error as a closed month or a missing right: the pairs are
        // tested here first, so the line is named when it is the cause.
        final fault = denied ? journalFxFault(rows) : null;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text(_unsure
                ? 'We could not confirm this entry. Press Post again: it '
                    'will not be entered twice.'
                : fault != null
                    ? 'Nothing was posted. ${fault.message}'
                    : denied
                        // The database does not say which of the two it was.
                        ? 'Nothing was posted. Either '
                            '${DateFormat('MMMM yyyy').format(date)} is '
                            'closed for new entries, or your login may not '
                            'post. Change the date, or ask your Accounts '
                            'Admin.'
                        : 'Journal failed — nothing was posted: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _reset() => setState(() {
        _savedRef = null;
        _refNo = null;
        _unsure = false;
        // Today again: the next entry must not land in the month the
        // last one was dated back to.
        _date = DateTime.now();
        _cur = 'PKR';
        _roe.clear();
        _roeReason.clear();
        _roeTouched = false;
        _reasonDemanded = false;
        _stamp = null;
        // An answer still on its way belongs to the entry before.
        _rateLoading = false;
        _rateAsks++;
        _description.clear();
        _reference.clear();
        _attachmentData = null;
        _attachmentName = '';
        for (final l in _lines) {
          l.dispose();
        }
        _lines
          ..clear()
          ..addAll([_JLine(), _JLine()..debit = false]);
      });

  @override
  Widget build(BuildContext context) {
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
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];
    final balanced = _isBalanced(parties);

    final approves = perms.can('approve');
    Widget framed(Widget child) => widget.inWindow
        ? PopScope<Object?>(
            canPop: !_saving && !_typed,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _leave();
            },
            child: child)
        : child;

    if (_savedRef != null) {
      // The chain card of this sitting (owner, 22 Dec), in the window's
      // frame: a login that may not approve is told, and the window can
      // be closed from here.
      return framed(JournalPostedCard(
        chain: _postedChain,
        index: _chainIndex,
        fallbackRef: _savedRef!,
        fallbackSummary: '${_lines.length} lines · ${_rs(_drTotal)} balanced',
        waitsApproval: !approves,
        inWindow: widget.inWindow,
        onClose: () => Navigator.of(context).pop(),
        onBack: () => setState(() => _chainIndex--),
        onForward: () => setState(() => _chainIndex++),
        onAddAnother: _reset,
        onEdit: (refNo) async {
          // The first row of the number as this sitting wrote it, else
          // asked of the database by number. Never the ledger stream's
          // last value: a stream nobody listens to never has one, and
          // from the menu's Journal Entry page nothing else listens, so
          // the door stayed shut there ("Still loading", every press).
          final messenger = ScaffoldMessenger.of(context);
          var txn = _postedRows[refNo];
          if (txn == null) {
            try {
              final got = await FirebaseFirestore.instance
                  .collection('finTxns')
                  .where('refNo', isEqualTo: refNo)
                  .where('voucher', isEqualTo: VoucherType.journal.name)
                  .get();
              final docs = got.docs.toList()
                ..sort((a, b) => a.id.compareTo(b.id));
              if (docs.isNotEmpty) {
                txn = FinTxn.fromMap(docs.first.id, docs.first.data());
              }
            } catch (_) {
              // Said below.
            }
          }
          if (!context.mounted) return;
          if (txn == null) {
            messenger.showSnackBar(SnackBar(
                content: Text('Could not open $refNo from here. Find it '
                    'in Vouchers.')));
            return;
          }
          showVoucherDetail(context, txn);
        },
      ));
    }
    final narrated = _description.text.trim().isNotEmpty;
    final allAccounts = _lines.every((l) => l.accountId != null);
    final allParties = _lines.every((l) =>
        !journalNeedsParty(l.accountId) || l.partyId != null);
    final options = journalAccountOptions(accounts, parties);
    final allAmounts = _lines.every((l) => l.value > 0);
    final equal = _drTotal > 0 && _drTotal == _crTotal;
    final rateReady = _rate > 0 && !_rateLoading;

    Widget accountField(int i, _JLine l) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Autocomplete<JournalAccountOption>(
            key: ValueKey(
                'journal-account-$i-${l.partyId ?? l.accountId ?? 'none'}'),
            initialValue: TextEditingValue(text: l.label ?? ''),
            displayStringForOption: (o) => o.name,
            optionsBuilder: (v) => journalSearchAccounts(options, v.text),
            onSelected: (o) => setState(() {
              l.accountId = o.accountId;
              l.partyId = o.partyId;
              l.label = o.name;
              l.detail = o.detail;
            }),
            fieldViewBuilder: (context, ctl, focus, onSubmit) =>
                TextField(
              key: ValueKey('journal-account-field-$i'),
              controller: ctl,
              focusNode: focus,
              decoration: InputDecoration(
                labelText: 'Account',
                hintText: 'Search any account',
                helperText: l.label == null
                    ? 'Client, agent, vendor, bank, cash, expense — '
                        'any account, one search.'
                    : (l.detail ?? ''),
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: l.accountId == null
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () {
                          ctl.clear();
                          setState(() {
                            l.accountId = null;
                            l.partyId = null;
                            l.label = null;
                            l.detail = null;
                          });
                        },
                      ),
              ),
              onChanged: (t) {
                if (l.accountId != null && t != l.label) {
                  setState(() {
                    l.accountId = null;
                    l.partyId = null;
                    l.label = null;
                    l.detail = null;
                  });
                }
              },
            ),
            optionsViewBuilder: (context, onSelected, opts) => Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                      maxHeight: 300, maxWidth: 460),
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final o in opts)
                        ListTile(
                          key: ValueKey(
                              'journal-option-${o.partyId ?? o.accountId}'),
                          dense: true,
                          title: Text(o.name,
                              style: AppType.bodySmall().copyWith(
                                  color: cc.textPrimary,
                                  fontWeight: FontWeight.w600)),
                          subtitle: o.detail.isEmpty
                              ? null
                              : Text(o.detail,
                                  style: AppType.bodySmall()),
                          onTap: () => onSelected(o),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          key: ValueKey('journal-browse-$i'),
          tooltip: 'Choose an account',
          icon: const Icon(Icons.manage_search_outlined),
          onPressed: () async {
            final picked = await showSearchPicker(context,
                title: 'Account',
                icon: Icons.account_tree_outlined,
                options: [
                  for (final (n, o) in options.indexed)
                    PickOption('$n', o.name,
                        subtitle: o.detail, search: o.search),
                ]);
            final o = picked == null
                ? null
                : options[int.tryParse(picked) ?? -1];
            if (o == null) return;
            setState(() {
              l.accountId = o.accountId;
              l.partyId = o.partyId;
              l.label = o.name;
              l.detail = o.detail;
            });
          },
        ),
        PopupMenuButton<String>(
          key: ValueKey('journal-new-$i'),
          tooltip: 'New account',
          icon: const Icon(Icons.add_circle_outline),
          onSelected: (v) =>
              v == 'party' ? _newParty(l) : _newAccount(l),
          itemBuilder: (context) => [
            if (perms.can('coa'))
              const PopupMenuItem(
                  value: 'account', child: Text('New account')),
            if (perms.can('parties'))
              const PopupMenuItem(
                  value: 'party',
                  child: Text('New client / agent / vendor')),
          ],
        ),
      ]);
    }

    Widget lineRow(int i, _JLine l, bool wide) {
      final side = SegmentedButton<bool>(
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
                states.contains(WidgetState.selected)
                    ? cc.onAccent
                    : null)),
      );
      final amount = MoneyField(
        key: ValueKey('journal-amount-$i'),
        label: 'Amount ($_cur)',
        currency: _cur,
        // The books are kept in rupees: what this line comes to there.
        below: _cur == 'PKR' || !rateReady || l.value <= 0
            ? ''
            : 'In rupees: PKR ${MoneyFormat().format(_toPkr(l.value))}',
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
      final fields = accountField(i, l);
      // PKR amounts, also shown in a foreign currency (owner,
      // 22 Dec): pick the currency, write the ROE, the foreign
      // amount comes by itself — PKR / ROE — beside the actual
      // rupees. The entry still balances in PKR.
      final fxRow = _cur != 'PKR'
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 10, left: 38),
              child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 170,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('journal-show-cur-$i'),
                        initialValue: l.showCur,
                        decoration: const InputDecoration(
                            labelText: 'Also show in', isDense: true),
                        items: [
                          for (final c in <String>{
                            'PKR', 'SAR', 'USD', 'AED',
                            for (final c in ref
                                    .watch(fxCurrenciesProvider)
                                    .value ??
                                const <FxCurrency>[])
                              if (c.active) c.code,
                          })
                            DropdownMenuItem(
                                value: c,
                                child: Text(
                                    c == 'PKR' ? 'PKR only' : c)),
                        ],
                        onChanged: (v) =>
                            _pickShowCurrency(l, v ?? 'PKR'),
                      ),
                    ),
                    if (l.showCur != 'PKR') ...[
                      SizedBox(
                        width: 190,
                        child: TextField(
                          key: ValueKey('journal-show-roe-$i'),
                          controller: l.roe,
                          keyboardType:
                              const TextInputType.numberWithOptions(
                                  decimal: true),
                          // An emptied box is not a rate typed by hand:
                          // the next date fills it again.
                          onChanged: (v) => setState(
                              () => l.roeTouched = v.trim().isNotEmpty),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: 'ROE (PKR per 1 ${l.showCur})',
                            helperText: l.rateLoading
                                ? 'Loading the rate of $_dayWords…'
                                : l.stamp == null || l.stamp!.missing
                                    ? 'Shown at this rate; the rupees '
                                        'stay as typed.'
                                    : 'Daily rate of $_dayWords: '
                                        '${l.stamp!.rate}',
                            helperMaxLines: 2,
                            errorText: parseRateInput(l.roe.text).error ??
                                (l.showRate > 0 || l.rateLoading
                                    ? null
                                    : l.stamp == null
                                        ? 'The daily rate did not load. '
                                            'Write the ROE.'
                                        : l.stamp!.missing
                                            ? 'No daily rate for '
                                                '$_dayWords. Write the ROE.'
                                            : 'Write the ROE'),
                            errorMaxLines: 3,
                          ),
                        ),
                      ),
                      if (l.needsReason)
                        SizedBox(
                          width: 240,
                          child: TextField(
                            key: ValueKey('journal-show-reason-$i'),
                            controller: l.roeReason,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Reason for a different rate *',
                              helperText: 'Only when this is not the '
                                  'daily rate.',
                            ),
                          ),
                        ),
                      Text(
                        l.showFx == null
                            ? 'PKR amount / ROE = ${l.showCur} amount'
                            : '= ${l.showCur} '
                                '${MoneyFormat().format(l.showFx!)}'
                                '  ·  PKR '
                                '${MoneyFormat().format(l.value)} actual',
                        key: ValueKey('journal-show-fx-$i'),
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ]),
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
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                    padding: const EdgeInsets.only(top: 28), child: number),
                const SizedBox(width: 12),
                Padding(padding: const EdgeInsets.only(top: 24), child: side),
                const SizedBox(width: 12),
                Expanded(child: fields),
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
                    side,
                    const Spacer(),
                    if (_lines.length > 2) remove,
                  ]),
                  const SizedBox(height: 10),
                  fields,
                  const SizedBox(height: 10),
                  amount,
                ],
              ),
              ?fxRow,
            ]),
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
        if (_cur != 'PKR') check('Rate entered', rateReady),
        if (_cur == 'PKR' &&
            _lines.any((l) => l.showCur != 'PKR'))
          check(
              'ROE written on every foreign-currency line',
              _lines.every(
                  (l) => l.showCur == 'PKR' || l.showRate > 0)),
        Divider(height: 24, color: cc.line),
        figure('Total debits', _drTotal),
        figure('Total credits', _crTotal),
        figure('Difference', (_drTotal - _crTotal).abs(),
            color: _drTotal == _crTotal ? cc.success : cc.error),
        Divider(height: 24, color: cc.line),
        Text(
            'Any adjustment posts here — refund, vendor payment, '
            'loss, correction. Pick any account by name; its ledger '
            'and the books behind it move together. A posted journal '
            'can be voided/reversed, never edited.',
            style: AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontSize: 11.5)),
        if (!approves) ...[
          const SizedBox(height: AppSpace.sm),
          Text(
              'Your entries post as PENDING until an approver '
              'confirms them.',
              key: const ValueKey('journal-pending-note'),
              style: AppType.bodySmall(color: cc.error)
                  .copyWith(fontSize: 11.5)),
        ],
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
                                labelText: 'Narration / description *',
                                helperText:
                                    'What the ledger shows for this entry.',
                                isDense: true),
                          ),
                        );
                      }),
                      SizedBox(
                        width: 200,
                        child: TextField(
                          key: const ValueKey('journal-reference'),
                          controller: _reference,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                              labelText: 'Reference (optional)',
                              hintText: 'e.g. bank ref, invoice no.',
                              isDense: true),
                        ),
                      ),
                      SizedBox(
                        width: 130,
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey('journal-currency'),
                          initialValue: _cur,
                          decoration: const InputDecoration(
                              labelText: 'Amounts in', isDense: true),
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
                            // An emptied box is not a rate typed by hand:
                            // the next date fills it again.
                            onChanged: (v) => setState(
                                () => _roeTouched = v.trim().isNotEmpty),
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'ROE (PKR per 1 $_cur)',
                              helperText: _rateLoading
                                  ? 'Loading the rate of $_dayWords…'
                                  : _stamp == null || _stamp!.missing
                                      ? 'Posted in rupees at this rate.'
                                      : 'Daily rate of $_dayWords: '
                                          '${_stamp!.rate}',
                              helperMaxLines: 2,
                              errorText: _rateProblem,
                              errorMaxLines: 4,
                            ),
                          ),
                        ),
                      if (_needsReason)
                        SizedBox(
                          width: 260,
                          child: TextField(
                            key: const ValueKey('journal-roe-reason'),
                            controller: _roeReason,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Reason for a different rate *',
                              helperText: 'Only when this is not the daily '
                                  'rate.',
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
                          if (picked != null && mounted) {
                            setState(() => _date = picked);
                            // The rates of that day, not of today: the
                            // voucher's and every line's.
                            await _loadRates();
                          }
                        },
                        icon: const Icon(Icons.event, size: 16),
                        label: Text(DateFormat('d MMM yyyy').format(_date)),
                      ),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        OutlinedButton.icon(
                          onPressed: _attach,
                          icon: const Icon(Icons.attach_file, size: 16),
                          label: Text(
                              _attachmentData == null
                                  ? 'Attach document (optional)'
                                  : 'Attached: $_attachmentName',
                              overflow: TextOverflow.ellipsis),
                        ),
                        if (_attachmentData != null)
                          IconButton(
                            tooltip: 'Remove attachment',
                            onPressed: () => setState(() {
                              _attachmentData = null;
                              _attachmentName = '';
                            }),
                            icon: const Icon(Icons.close, size: 16),
                          ),
                      ]),
                    ]),
              ),
              const SizedBox(height: AppSpace.md),
              WorkPanel(
                key: const ValueKey('journal-entry-lines'),
                title: '2 · Debit and credit lines',
                subtitle: 'Search any account on each line — client, '
                    'agent, vendor, bank, cash, expense. The two sides '
                    'must add up equal.',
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
      if (balanced && !_saving) _save(accounts, parties);
    }

    return framed(CallbackShortcuts(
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
                    padding: const EdgeInsets.all(AppSpace.md).copyWith(
                        right: widget.crossBeside > 0
                            ? widget.crossBeside
                            : null),
                    children: [
                      const SectionToolbar(
                        title: 'Journal Voucher',
                        subtitle: 'The general adjustment entry — '
                            'refund, vendor payment, loss or any '
                            'correction. Any head, any account, either '
                            'side; it posts only when it balances.',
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
                final linesReady =
                    allAccounts && allParties && allAmounts && equal;
                final balanceChip = balanced
                    ? const StatusChip.confirmed('BALANCED')
                    : linesReady &&
                            (_rateLoading ||
                                _lines.any((l) => l.rateLoading))
                        ? const StatusChip.draft('LOADING THE RATE')
                        : StatusChip.cancelled(!allAccounts || !allParties
                            ? 'PICK AN ACCOUNT ON EVERY LINE'
                            : _drTotal != _crTotal
                                ? 'OUT BY ${_rs((_drTotal - _crTotal).abs())}'
                                : _cur == 'PKR' &&
                                        _lines.any((l) =>
                                            l.showCur != 'PKR' &&
                                            l.showRate <= 0)
                                    ? 'WRITE THE ROE'
                                    : linesReady
                                        // Only the rate is left.
                                        ? 'ENTER THE RATE'
                                        : 'EVERY LINE NEEDS AN AMOUNT');
                final postAction = _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : FilledButton.icon(
                        onPressed: balanced
                            ? () => _save(accounts, parties)
                            : null,
                        style: FilledButton.styleFrom(
                            backgroundColor: cc.ink800,
                            foregroundColor: cc.onAccent,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 15)),
                        icon: const Icon(Icons.post_add, size: 17),
                        label: const Tooltip(
                            message: 'Ctrl+Enter',
                            child: Text('Post journal')),
                      );
                if (constraints.maxWidth < 480) {
                  // On a phone held upright the Post button beside the
                  // two figures left them 80 px each, and the operator
                  // confirmed 'PKR 108…' (22 Dec). The totals have their
                  // own line; the chip and the button share the next, the
                  // button dropping under the chip when the two do not
                  // fit. A phone held sideways keeps the lower bar below,
                  // so the box being typed in stays above the keyboard.
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        Flexible(child: _total('DEBITS', _drTotal)),
                        const SizedBox(width: AppSpace.lg),
                        Flexible(child: _total('CREDITS', _crTotal)),
                      ]),
                      const SizedBox(height: AppSpace.sm),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpace.sm,
                          runSpacing: AppSpace.sm,
                          children: [balanceChip, postAction],
                        ),
                      ),
                    ],
                  );
                }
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
    ));
  }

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
                fontFeatures: const [FontFeature.tabularFigures()])),
      ],
    );
  }
}


/// One voucher posted this sitting, as the posted card shows it.
typedef PostedVoucher = ({
  String ref,
  String narration,
  List<String> lines,
  String total,
});

/// Posted popup card (owner, 22 Dec): Add another voucher keeps
/// the chain going (third, fourth…), Back/Forward walk the
/// vouchers posted this sitting, and any of them opens in the entry
/// window.
class JournalPostedCard extends StatelessWidget {
  const JournalPostedCard({
    super.key,
    required this.chain,
    required this.index,
    required this.fallbackRef,
    required this.fallbackSummary,
    required this.onBack,
    required this.onForward,
    required this.onAddAnother,
    required this.onEdit,
    this.waitsApproval = false,
    this.inWindow = false,
    this.onClose,
  });

  final List<PostedVoucher> chain;
  final int index;
  final String fallbackRef;
  final String fallbackSummary;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onAddAnother;
  final void Function(String ref) onEdit;

  /// The login may not approve: the entry counts only once an approver
  /// confirms it, and the card says so.
  final bool waitsApproval;

  /// Shown in the New Voucher window, which has a Close of its own here;
  /// as a page there is nothing to close.
  final bool inWindow;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final at = chain.isEmpty ? -1 : index.clamp(0, chain.length - 1);
    final shown = at < 0 ? null : chain[at];
    return Center(
      child: SingleChildScrollView(
        child: Container(
          key: const ValueKey('journal-posted-card'),
          constraints: const BoxConstraints(maxWidth: 560),
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e1,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.check_circle, size: 52, color: cc.success),
            const SizedBox(height: AppSpace.md),
            Text('Journal ${shown?.ref ?? fallbackRef} posted',
                style: AppType.h2().copyWith(fontSize: 22)),
            const SizedBox(height: 6),
            Text(
                shown == null
                    ? fallbackSummary
                    : '${shown.lines.length} lines · ${shown.total} balanced'
                        '${chain.length > 1 ? ' · voucher ${at + 1} of ${chain.length} this sitting' : ''}',
                style: AppType.body()),
            if (waitsApproval) ...[
              const SizedBox(height: 6),
              Text(
                  'Waiting for approval. It counts in balances and '
                  'statements once an approver confirms it.',
                  key: const ValueKey('journal-waits'),
                  textAlign: TextAlign.center,
                  style: AppType.bodySmall(color: cc.error)),
            ],
            if (shown != null && shown.narration.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(shown.narration,
                  textAlign: TextAlign.center, style: AppType.bodySmall()),
            ],
            if (shown != null) ...[
              const SizedBox(height: AppSpace.sm),
              for (final line in shown.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(line, style: AppType.bodySmall()),
                ),
            ],
            const SizedBox(height: AppSpace.lg),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (inWindow)
                  OutlinedButton(
                    key: const ValueKey('journal-done'),
                    onPressed: onClose,
                    child: const Text('Close'),
                  ),
                OutlinedButton.icon(
                  key: const ValueKey('journal-chain-back'),
                  onPressed: at > 0 ? onBack : null,
                  icon: const Icon(Icons.arrow_back, size: 17),
                  label: const Text('Back'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('journal-chain-forward'),
                  onPressed: at < chain.length - 1 ? onForward : null,
                  icon: const Icon(Icons.arrow_forward, size: 17),
                  label: const Text('Forward'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('journal-chain-edit'),
                  onPressed:
                      shown == null ? null : () => onEdit(shown.ref),
                  // It opens the entry window. A posted journal is voided
                  // or reversed as a whole, never edited line by line, so
                  // the button does not promise an edit.
                  icon: const Icon(Icons.open_in_new, size: 17),
                  label: const Text('Open this voucher'),
                ),
                FilledButton.icon(
                  key: const ValueKey('journal-add-another'),
                  onPressed: onAddAnother,
                  style: FilledButton.styleFrom(
                      backgroundColor: cc.ink800,
                      foregroundColor: cc.onAccent),
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('Add another voucher'),
                ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}
