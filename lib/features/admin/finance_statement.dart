import '../../data/models/permissions.dart' show canCost;
import 'vendor_bill_trail.dart';
import 'widgets/admin_responsive.dart';
import 'safeguards.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/utils/format.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/csv_import.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/invoice_pdf.dart';
import '../../core/utils/export/statement_pdf.dart';
import '../../core/utils/export/voucher_pdf.dart'
    show printVoucherPdf, voucherPdfLines;
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/cost_places.dart' show costLinesOf;
import '../../data/cost_steps.dart' show costBillRef, takenBackWords;
import '../../data/document_email.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart'
    show
        InvoiceCostLine,
        costReversalRef,
        costStatementDetails,
        isReversedCostPair,
        linkedInvoiceOf,
        passengerNamesOnLine,
        reversedCostPairs,
        staffCostDetails;
import '../../data/fx_api.dart';
import '../../data/import_dedupe.dart';
import '../../data/invoice_payment.dart'
    show invoiceNumberFromReceipt, otherPartsOf, paidOnOf, partOfPaymentText;
import '../../data/ledger_entry.dart'
    show EditRouteKind, EntryWords, editRouteOf, ledgerEntryOf;
import '../../data/models/cms_models.dart'
    show
        Department,
        InvoiceDoc,
        kServiceCategories,
        serviceCategoryLabel,
        serviceCategoryOf;
import '../../data/models/finance_models.dart';
import '../../data/payment_rows.dart';
import '../../data/repositories.dart' show paymentSettingsProvider;
import 'admin_invoices.dart' show showInvoiceEditor;
import 'cost_register.dart' show setCostEntryVoided;
import 'invoice_costs_dialog.dart' show canAllocateCosts, showInvoiceCosts;
import 'admin_providers.dart';
import 'combined_receipt_dialog.dart' show receiptPaper;
import 'invoice_posting_queue.dart';
import 'ledger_entry_actions.dart'
    show
        EntryLinesSection,
        compareEntryDisplay,
        correctionRows,
        editEntry,
        voidEntry,
        voidedByLines;
import 'payment_entry.dart';
import 'receipt_edit_dialog.dart' show showReceiptEditor;
import 'widgets/admin_ui.dart';
import 'widgets/app_table.dart';
import 'widgets/console_components.dart';
import 'widgets/payment_tags.dart';
import 'widgets/search_picker.dart';
import 'widgets/send_email_dialog.dart';

/// Posts a vendor's exchange difference as one journal entry: a loss
/// is Dr Exchange Loss, Cr the vendor's payable; a gain the reverse.
typedef FxDiffPoster = Future<AutoPostResult> Function(
    {required String refNo,
    required num amountPkr,
    required bool loss,
    required String partyId,
    required String description});

final fxDiffPosterProvider = Provider<FxDiffPoster>((ref) => (
        {required refNo,
        required amountPkr,
        required loss,
        required partyId,
        required description}) =>
    ref.read(adminRepoProvider).autoPost(
        voucher: VoucherType.journal,
        refNo: refNo,
        amountPkr: amountPkr,
        debitAccountId: loss ? kFxLossId : kAccountsPayableId,
        creditAccountId: loss ? kAccountsPayableId : kFxGainId,
        partyId: partyId,
        description: description));

/// The currency a vendor statement is also shown in.
const kVendorStatementCurrency = 'SAR';

/// Party account statements — agent (B2B) and customer (B2C), scoped
/// to Visa services by default per the owner's directive. Available to
/// the accounts department and finance sub-users; exports a premium
/// light PDF plus CSV.
class PartyStatementsScreen extends StatelessWidget {
  const PartyStatementsScreen({super.key, this.type = ''});

  /// 'agent' for Agent Statements: agents only. '' offers both.
  final String type;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: StatementBody(lockedType: type),
    );
  }
}

/// The statement periods offered beside From and To.
const kStatementPresets = <String, String>{
  'all': 'All time',
  'month': 'This month',
  'lastMonth': 'Previous month',
  'm3': 'Last 3 months',
  'm6': 'Last 6 months',
  'year': 'This year',
  'lastYear': 'Previous year',
  'custom': 'Custom date range',
};

/// The dates of a preset as of [now]; null for all time and custom.
DateTimeRange? statementPresetRange(String preset, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return switch (preset) {
    'month' => DateTimeRange(start: DateTime(now.year, now.month), end: today),
    'lastMonth' => DateTimeRange(
        start: DateTime(now.year, now.month - 1),
        end: DateTime(now.year, now.month, 0)),
    'm3' => DateTimeRange(start: DateTime(now.year, now.month - 2), end: today),
    'm6' => DateTimeRange(start: DateTime(now.year, now.month - 5), end: today),
    'year' => DateTimeRange(start: DateTime(now.year), end: today),
    'lastYear' => DateTimeRange(
        start: DateTime(now.year - 1), end: DateTime(now.year - 1, 12, 31)),
    _ => null,
  };
}

/// Opens the statement generator pre-locked to one party (used from
/// the Customers/Agents lists).
void showPartyStatementDialog(BuildContext context, Party party) {
  // The whole screen: the filters and the ledger need the width.
  showDialog(
    context: context,
    builder: (context) => Dialog.fullscreen(
      child: Column(children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const ValueKey('statement-close'),
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, size: 18),
            label: const Text('Close statement'),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.md, 0, AppSpace.md, AppSpace.md),
            child: StatementBody(fixedParty: party),
          ),
        ),
      ]),
    ),
  );
}

class StatementBody extends ConsumerStatefulWidget {
  const StatementBody({super.key, this.fixedParty, this.lockedType = ''});

  final Party? fixedParty;

  /// 'agent' shows agents only, with no Customers switch.
  final String lockedType;

  @override
  ConsumerState<StatementBody> createState() => _StatementBodyState();
}

class _StatementBodyState extends ConsumerState<StatementBody> {
  // 'customer' first: the business is B2C (owner decision, Aug 2026).
  // 'agent' remains selectable so historical agent statements render.
  late String _type =
      widget.lockedType.isEmpty ? 'customer' : widget.lockedType;
  String? _partyId;

  /// The period applied; null is all time, so that an account whose
  /// balance is nil still shows every entry it ever had.
  DateTimeRange? _range;
  String _preset = 'all';

  /// From and To as chosen, until Apply is pressed.
  DateTime? _from;
  DateTime? _to;

  /// The first entry of the account on screen: where all time starts.
  DateTime? _firstEntry;

  /// The computed statement, kept between rebuilds (owner, 20 Dec:
  /// statement screen stuck, page waiting). Building every detailed
  /// line of a big account in build() cost ~0.6s on a fast desktop
  /// VM for 3,000 lines — and build runs again on every keystroke,
  /// stream emission and tap, so the page never settled. The lines
  /// are computed once per (party, period, service, ledger snapshot,
  /// invoice snapshot) and reused until one of those changes.
  String? _stmtCacheKey;
  List<StatementLine> _stmtCacheLines = const [];
  List<LedgerRow> _stmtCacheRows = const [];
  num _stmtCacheOpening = 0;
  num _stmtCacheFxOpening = 0;
  num _stmtCacheFxPosted = 0;
  num _stmtCacheFxHidden = 0;
  int _stmtCacheOtherEntries = 0;
  num _stmtCacheOtherPkr = 0;
  bool _stmtCacheAnyFx = false;
  String _stmtCacheCur = kVendorStatementCurrency;
  List<num> _stmtCacheAging = const [0, 0, 0, 0];

  /// How many lines the statement of each account has (a payment is one),
  /// kept until the ledger changes: the account list is built again at every
  /// letter typed into its search.
  List<FinTxn>? _countedOf;
  List<InvoiceDoc>? _countedWith;
  final _counted = <String, int>{};
  Map<String, int> _linesOf(List<FinTxn> ledger, List<InvoiceDoc> papers) {
    if (identical(ledger, _countedOf) && identical(papers, _countedWith)) {
      return _counted;
    }
    _countedOf = ledger;
    _countedWith = papers;
    _counted.clear();
    for (final row in ledgerRows([
      for (final t in ledger)
        if (!t.voided && t.approved && t.partyId != null) t,
    ], onPaper: paymentNumbersOnPaper(papers))) {
      _counted.update(row.first.partyId!, (n) => n + 1, ifAbsent: () => 1);
    }
    return _counted;
  }

  void _choosePreset(String p) => setState(() {
        _preset = p;
        if (p == 'custom') return;
        _range = statementPresetRange(p, DateTime.now());
        _from = _range?.start;
        _to = _range?.end;
      });

  Future<void> _pickDay(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: (from ? _from : _to) ?? now,
        firstDate: DateTime(2015),
        lastDate: DateTime(now.year, now.month, now.day + 1),
        helpText: from ? 'Statement from' : 'Statement to');
    if (d == null) return;
    setState(() {
      from ? _from = d : _to = d;
      _preset = 'custom';
    });
  }

  void _applyDates() {
    final a = _from, b = _to;
    if (a == null || b == null) return;
    setState(() => _range = b.isBefore(a)
        ? DateTimeRange(start: b, end: a)
        : DateTimeRange(start: a, end: b));
  }
  /// The service category shown; '' for every service.
  String _service = '';
  String get _scopeLabel =>
      _service.isEmpty ? 'All services' : serviceCategoryLabel(_service);
  // One import at a time: a second run started while the first is
  // still posting races the per-row dedupe check — both runs see
  // "not in ledger yet" and both post (audit H-14).
  bool _importing = false;

  /// What "Print in" stands on. PKR prints the ledger as it is; another
  /// currency divides it by the rupees per one of it in [_printRate];
  /// "SAR as recorded" prints the actual SAR amount of every SAR entry
  /// and no rupee figure (owner, 22 Dec).
  String _printCur = 'PKR';
  final _printRate = TextEditingController();
  static const _asRecorded = ' as recorded';

  @override
  void dispose() {
    _printRate.dispose();
    super.dispose();
  }

  Future<void> _pickPrintCurrency(String cur) async {
    setState(() {
      _printCur = cur;
      _printRate.text = '';
    });
    if (cur == 'PKR' || cur.endsWith(_asRecorded)) return;
    try {
      final stamp = await ref.read(fxApiProvider).rate(cur);
      if (!mounted || _printCur != cur || _printRate.text.isNotEmpty) return;
      if (!stamp.missing && stamp.value > 0) {
        setState(() => _printRate.text = stamp.rate);
      }
    } catch (_) {
      // No daily rate to offer: the operator types one.
    }
  }

  /// Why the recorded amounts alone would not be this account, in a line.
  String _whyNotRecorded(FxStatement fx, DateTime until) {
    final n = fx.otherEntries;
    final entries = '$n ${n == 1 ? 'entry' : 'entries'} up to '
        '${_d.format(until)}';
    final why = fx.otherOpeningPkr == 0
        ? '$entries ${n == 1 ? 'is' : 'are'} not in ${fx.currency} '
            '(Rs ${_n.format(fx.otherPkr)})'
        : n == 0
            ? 'the opening balance is in rupees '
                '(Rs ${_n.format(fx.otherOpeningPkr.abs())})'
            : 'the opening balance and $entries are not in ${fx.currency}';
    return '${fx.currency}$_asRecorded is not offered: $why.';
  }

  static final _d = DateFormat('d MMM yy');
  static final _n = MoneyFormat();
  String _rs(num v) => v < 0 ? '(${_n.format(-v)})' : _n.format(v);

  DateTimeRange get _effectiveRange {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = _firstEntry;
    return _range ??
        DateTimeRange(
          start: first == null || first.isAfter(today)
              ? DateTime(now.year, now.month)
              : DateTime(first.year, first.month, first.day),
          end: today,
        );
  }

  // Settlement vouchers (receipts/payments/journal) are stamped with no
  // dept — money in settles the whole party, not one department — so a
  // departmental scope must keep them or every statement shows sales
  // with none of the customer's payments against them.
  bool _inScope(FinTxn t) =>
      _service.isEmpty ||
      serviceCategoryOf(t.dept) == _service ||
      (t.dept == null &&
          (t.voucher == VoucherType.receipt ||
              t.voucher == VoucherType.payment ||
              t.voucher == VoucherType.journal));

  @override
  void initState() {
    super.initState();
    final fixed = widget.fixedParty;
    if (fixed != null) {
      _type = fixed.type;
      _partyId = fixed.id;
      // A vendor's account is every department's bills: a hotel or a
      // transporter has no visa entries, and opened on "Visas only" its
      // statement was empty.
    }
  }

  /// One confirmed entry for the period's exchange difference: a loss
  /// is Dr Exchange Loss, Cr the vendor's payable; a gain the reverse.
  /// The reference is the vendor and the period, so the same period can
  /// never be posted twice; a correction voids the entry.
  Future<void> _postFx(Party party, num gain, DateTimeRange range) async {
    final loss = gain < 0;
    final amount = gain.abs();
    String d(DateTime x) => x.toIso8601String().substring(0, 10);
    final refNo =
        '$kFxDiffPrefix${party.id}-${d(range.start)}-${d(range.end)}';
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('Post exchange ${loss ? 'loss' : 'gain'}?'),
              content: SizedBox(
                width: 440,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${party.name}, ${d(range.start)} to '
                          '${d(range.end)}'),
                      const SizedBox(height: 10),
                      Text(
                          loss
                              ? 'Debit   Exchange Loss   Rs ${_n.format(amount)}\n'
                                  'Credit  Accounts ${party.isReceivable ? 'Receivable' : 'Payable'}, ${party.name}   Rs ${_n.format(amount)}'
                              : 'Debit   Accounts ${party.isReceivable ? 'Receivable' : 'Payable'}, ${party.name}   Rs ${_n.format(amount)}\n'
                                  'Credit  Exchange Gain   Rs ${_n.format(amount)}',
                          key: const ValueKey('statement-fx-entry'),
                          style: AppType.bodySmall()
                              .copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      Text(
                          'One journal entry, reference $refNo. The '
                          '${party.isReceivable ? 'customer' : 'vendor'}\'s rupee balance moves by this amount; '
                          'the ${party.isReceivable ? 'foreign-currency' : 'riyal'} balance does not change. To correct '
                          'it later, void the entry.',
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    ]),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('statement-fx-confirm'),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Post entry')),
              ],
            ));
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final description = 'Exchange ${loss ? 'loss' : 'gain'} on '
          '${party.name}, ${d(range.start)} to ${d(range.end)}';
      // A customer's difference moves the receivable, a vendor's the
      // payable.
      final r = party.isReceivable
          ? await ref.read(adminRepoProvider).autoPost(
              voucher: VoucherType.journal,
              refNo: refNo,
              amountPkr: amount,
              debitAccountId: loss ? kFxLossId : kAccountsReceivableId,
              creditAccountId: loss ? kAccountsReceivableId : kFxGainId,
              partyId: party.id,
              description: description)
          : await ref.read(fxDiffPosterProvider)(
              refNo: refNo,
              amountPkr: amount,
              loss: loss,
              partyId: party.id,
              description: description);
      messenger.showSnackBar(SnackBar(
          content: Text(switch (r) {
        AutoPostResult.posted => 'Exchange ${loss ? 'loss' : 'gain'} of Rs '
            '${_n.format(amount)} posted ($refNo).',
        AutoPostResult.blockedByVoid =>
          'This period was posted and voided before. Change the period '
              'by a day to post it again.',
        _ => 'This period was already posted; nothing new was entered.',
      })));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not post the entry. Nothing was entered.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    final txnsAsync = ref.watch(finTxnsProvider);
    if (!txnsAsync.hasValue) {
      return AsyncSection<List<FinTxn>>(
          value: txnsAsync,
          what: 'party statements',
          onRetry: () => ref.invalidate(finTxnsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final everyone = [
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        if (p.type == _type) p,
    ];
    final moved = {
      for (final t in txnsAsync.value!)
        if (!t.voided && t.approved) t.partyId,
    };
    // One that was switched off keeps his statement, at the end.
    final parties = [
      for (final p in everyone) if (p.enabled) p,
      for (final p in everyone)
        if (!p.enabled && (p.openingPkr != 0 || moved.contains(p.id))) p,
    ];
    final txns = txnsAsync.value!;
    final party = widget.fixedParty ??
        parties.where((p) => p.id == _partyId).firstOrNull;
    // The account list's balances and entry counts in ONE pass over
    // the ledger. Per row it was parties x ledger (800 agents x
    // 20,000 vouchers, twice a row) inside build — the list itself
    // froze the page before any statement opened (20 Dec).
    final listBalances = <String, num>{};
    if (party == null) {
      final byId = {for (final p in parties) p.id: p};
      for (final p in parties) {
        listBalances[p.id] = p.openingPkr;
      }
      for (final t in txns) {
        if (t.voided || !t.approved) continue;
        final owner = byId[t.partyId];
        if (owner == null) continue;
        listBalances[owner.id] = money2(
            (listBalances[owner.id] ?? 0) + partySignedAmount(owner, t));
      }
    }
    final invoicesList =
        ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final listEntries =
        party == null ? _linesOf(txns, invoicesList) : const <String, int>{};
    // Every approved entry of the account, whatever its balance is.
    final history = party == null
        ? const <FinTxn>[]
        : [
            for (final t in txns)
              if (!t.voided &&
                  t.approved &&
                  t.partyId == party.id &&
                  partySignedAmount(party, t) != 0)
                t,
          ];
    // What waits for approval is in none of the figures below.
    final waits = party == null ? '' : waitingEntriesText(party, txns);
    _firstEntry = history.isEmpty
        ? null
        : history.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b);
    final lastEntry = history.isEmpty
        ? null
        : history.map((t) => t.date).reduce((a, b) => a.isAfter(b) ? a : b);
    final range = _effectiveRange;
    final rangeEnd = range.end.add(const Duration(days: 1));

    // Statement math: opening = party opening + everything in scope
    // before the range; lines = in-scope vouchers inside the range.
    num opening = 0;
    // A vendor's riyal side: what was recorded in SAR on each entry.
    num fxOpening = 0;
    var anyFx = false;
    var stmtCur = kVendorStatementCurrency;
    // Exchange gain (+) or loss (−) already posted inside the period.
    num fxPosted = 0;
    // The exchange difference that fell on a pair not on show.
    num fxHidden = 0;
    // What the whole account holds outside that currency, up to the
    // period's end and whatever service is on show.
    var otherEntries = 0;
    num otherPkr = 0;
    var lines = <StatementLine>[];
    // What stands behind each line, same index: a statement row opens its
    // invoice, voucher or payment (owner, 20 Dec), it is not a dead line
    // of figures.
    var lineRows = <LedgerRow>[];
    List<num> aging = const [0, 0, 0, 0];
    // The payment of a receipt whose words do not say it any more.
    final onPaper = paymentNumbersOnPaper(invoicesList);
    final stmtKey = party == null
        ? null
        : '${party.id}|${range.start}|${range.end}|$_service|'
            '${identityHashCode(txns)}|${txns.length}|'
            '${identityHashCode(invoicesList)}|${invoicesList.length}';
    if (party != null && stmtKey == _stmtCacheKey) {
      lines = _stmtCacheLines;
      lineRows = _stmtCacheRows;
      opening = _stmtCacheOpening;
      fxOpening = _stmtCacheFxOpening;
      fxPosted = _stmtCacheFxPosted;
      fxHidden = _stmtCacheFxHidden;
      otherEntries = _stmtCacheOtherEntries;
      otherPkr = _stmtCacheOtherPkr;
      anyFx = _stmtCacheAnyFx;
      stmtCur = _stmtCacheCur;
      aging = _stmtCacheAging;
    } else if (party != null) {
      opening = party.openingPkr;
      final invoiceByNumber = <String, InvoiceDoc>{
        for (final d in invoicesList)
          if (d.kind == 'invoice') d.number: d,
      };
      final costs = ref.watch(costLinesProvider);
      // Invoice detail strings, once per invoice: the same invoice
      // can stand on several lines, and building its travellers'
      // detail is the expensive string work in this loop.
      final detailCache = <String, List<String>>{};
      List<String> detailsOf(InvoiceDoc? d) => d == null
          ? const []
          : detailCache.putIfAbsent(d.number, () => d.detailLines);
      // The one display order (Release 3, G4): date, then when it was
      // entered, a sale before its receipt, then id. The entry window's
      // "Balance after", the General Ledger and the PDF sort the same way,
      // so two entries of one day read the same everywhere.
      final mine = txns
          .where((t) =>
              !t.voided &&
              t.approved &&
              t.partyId == party.id &&
              _inScope(t))
          .toList()
        ..sort(compareEntryDisplay);
      // The currency this party is billed in: the one most of its
      // foreign entries carry. A customer invoiced in SAR or USD has
      // the same second set of figures as a vendor.
      final seen = <String, int>{};
      for (final t in mine) {
        if (t.currency != 'PKR' && t.amountFx > 0) {
          seen[t.currency] = (seen[t.currency] ?? 0) + 1;
        }
      }
      if (seen.isNotEmpty) {
        stmtCur = (seen.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
            .first
            .key;
      }
      // A reversed cost pair (old combined bill + its reversal)
      // nets to nothing: the vendor statement shows only the
      // standing entries, balance unchanged (owner, 22 Dec).
      final (:reversals, :takenBack, :leftOut) =
          reversedCostPairs(history, from: range.start, until: rangeEnd);
      final carry = FxCarry();
      // What each entry of the period does, in the order of the books.
      final shown =
          <FinTxn, ({num signed, num? fx, num? fxDiff, bool fxPosting})>{};
      for (final t in mine) {
        // Left out of the rows, never of the exchange working: every
        // month must carry the same riyals at the same rupees.
        final hidden = isReversedCostPair(t, leftOut);
        final signed = partySignedAmount(party, t);
        if (signed == 0) continue;
        final fx = t.currency == stmtCur && t.amountFx > 0
            ? (signed > 0 ? t.amountFx : -t.amountFx)
            : null;
        if (fx != null && !hidden && !t.date.isAfter(rangeEnd)) anyFx = true;
        // An exchange difference already posted for this vendor: it
        // moves the rupee balance only, and is counted against the
        // gain or loss still to post.
        final isFxPost = t.refNo.startsWith(kFxDiffPrefix);
        if (isFxPost &&
            !t.date.isBefore(range.start) &&
            t.date.isBefore(rangeEnd)) {
          fxPosted += party.isReceivable ? signed : -signed;
        }
        // A vendor settled for fewer rupees is a gain; a customer who
        // paid fewer rupees than billed is a loss. A reversal settles
        // nothing, it only takes its bill back out.
        final carried = fx == null || !t.date.isBefore(rangeEnd)
            ? null
            : !reversals.containsKey(t.refNo)
                ? carry.apply(fx, signed.abs())
                : takenBack.containsKey(t.refNo)
                    ? carry.takeBack(fx, signed.abs())
                    : null;
        final fxDiff = carried == null
            ? null
            : party.isReceivable
                ? -carried
                : carried;
        if (hidden) {
          if (!t.date.isBefore(range.start)) fxHidden += fxDiff ?? 0;
          continue;
        }
        if (t.date.isBefore(range.start)) {
          opening += signed;
          fxOpening += fx ?? 0;
          continue;
        }
        if (!t.date.isBefore(rangeEnd)) continue;
        shown[t] =
            (signed: signed, fx: fx, fxDiff: fxDiff, fxPosting: isFxPost);
      }
      // One payment is one line with all of its money, at the place of its
      // first part, however many invoices it was shared over (owner, 23
      // Dec): the bank and the agent's own books have it once. The sums and
      // the exchange working above went through the entries one by one, and
      // are what they were.
      final lineOf = {
        for (final r in ledgerRows(history, onPaper: onPaper))
          if (r.isShared)
            for (final t in r.txns) t: r,
      };
      final payments = wholePayments(txns, onPaper: onPaper);
      final what = party.isReceivable ? 'invoice' : 'bill';
      // Added up exactly, said to the paisa: 15,250.3 + 10,880.4 - 26,130.7 is
      // less than 0 to a computer, and a settled account closed at "Rs (0)".
      num bal = opening, fxBal = fxOpening;
      opening = money2(opening);
      fxOpening = _fx4(fxOpening);
      for (final row in ledgerRows(shown.keys, onPaper: onPaper)) {
        final t = row.first;
        // Of one service only a part of the payment may be on show.
        final all = lineOf[t] ?? row;
        // The bank's paper has the whole payment. This line may have a part of
        // it: of one service, or because an invoice went to another account
        // with its money, or the day or the bank of one part was corrected.
        final whole = wholeOf(row, payments);
        num signed = 0;
        num? fx, fxDiff;
        for (final x in row.txns) {
          final e = shown[x]!;
          signed += e.signed;
          if (e.fx != null) fx = (fx ?? 0) + e.fx!;
          if (e.fxDiff != null) fxDiff = (fxDiff ?? 0) + e.fxDiff!;
        }
        if (row.isShared) {
          signed = money2(signed);
          if (fx != null) fx = _fx4(fx);
          if (fxDiff != null) fxDiff = money2(fxDiff);
        }
        bal += signed;
        fxBal += fx ?? 0;
        final tags = _isPayment(party, t)
            ? tagsOfPayment(row, invoiceByNumber)
            : const <PaymentTag>[];
        lines.add(StatementLine(
          date: t.date,
          voucherLabel: statementVoucherLabel(party, t),
          ref: all.number,
          details: all.isShared
              ? paymentWords(row)
              : statementEntryDetails(
                  t,
                  invoicesList,
                  costs: costs,
                  fallback: statementVoucherLabel(party, t),
                  saleDetails: t.voucher == VoucherType.sale
                      ? detailsOf(invoiceByNumber[t.refNo])
                      : const [],
                ).join('\n'),
          invoiceNo: tags.isEmpty
              ? statementInvoiceText(t, invoiceByNumber)
              : paymentTagsInShort(tags, what: what),
          passenger: t.voucher == VoucherType.sale
              ? statementPassengers(invoiceByNumber[t.refNo])
              : costPassengerNames(t, invoicesList, costs),
          service: servicesOfPayment(row),
          payRef: t.voucher == VoucherType.sale
              ? ''
              : all.isShared || tags.isNotEmpty && !party.isReceivable
                  ? [
                      all.number,
                      paymentFacts(paymentWords(row)).reference,
                    ].where((s) => s.isNotEmpty).join(' · ')
                  : statementPayRef(t),
          debit: signed > 0 ? signed : 0,
          credit: signed < 0 ? -signed : 0,
          balance: money2(bal),
          fx: fx,
          fxBalance: _fx4(fxBal),
          fxRate: fx == null ? 0 : row.fxRate,
          fxDiff: fxDiff,
          fxPosting: shown[t]!.fxPosting,
          payment: _isPayment(party, t) &&
              (all.isShared ||
                  whole != null ||
                  tags.isNotEmpty &&
                      party.isReceivable &&
                      _ownWords.hasMatch(t.narration)),
          tags: tags,
          tagsFx: tags.isEmpty || fx == null
              ? const []
              : tagsFxOfPayment(row, invoiceByNumber),
          tagsCurrency: fx == null ? '' : stmtCur,
          // A bill that was taken back stands on no line here, and the tag
          // still names it.
          note: [
            if (!party.isReceivable)
              for (final g in tags)
                if (leftOut.contains(costReversalRef(g.number)))
                  takenBackWords(g.number, txns),
          ].where((s) => s.isNotEmpty).join(' '),
          wholePkr: whole?.amountPkr ?? 0,
          wholeFx: whole != null &&
                  whole.txns.every((x) => x.currency == t.currency)
              ? whole.amountFx
              : 0,
        ));
        lineRows.add(all);
      }
      // A rupee entry before the period, or of another service, is as
      // much a part of what is owed as one on show. An exchange
      // difference is rupees by nature and leaves nothing out. Counted as
      // the lines are: a payment once.
      for (final row in ledgerRows([
        for (final t in history)
          if (t.date.isBefore(rangeEnd) &&
              !t.refNo.startsWith(kFxDiffPrefix) &&
              !(t.currency == stmtCur && t.amountFx > 0) &&
              !isReversedCostPair(t, leftOut))
            t,
      ], onPaper: onPaper)) {
        otherEntries++;
        otherPkr += row.amountPkr;
      }
      // As of the statement's own period end — a Jan–Mar statement
      // must not print today's buckets under a Jan–Mar heading.
      //
      // The SAME instant the lines stop at, not `range.end`.
      // showDateRangePicker returns midnight, and partyAging cuts on
      // `!t.date.isAfter(asOf)`, so a payment timestamped any time on
      // the closing day was in the lines and absent from the buckets.
      // The statement then printed "Closing balance Rs 0" beside an
      // aging strip showing the same customer 80,000 overdue — one
      // document contradicting itself, handed to the customer. Month
      // end is exactly when payments land.
      aging = partyAging(party, txns.where(_inScope).toList(),
          rangeEnd.subtract(const Duration(milliseconds: 1)));
      _stmtCacheKey = stmtKey;
      _stmtCacheLines = lines;
      _stmtCacheRows = lineRows;
      _stmtCacheOpening = opening;
      _stmtCacheFxOpening = fxOpening;
      _stmtCacheFxPosted = fxPosted;
      _stmtCacheFxHidden = fxHidden;
      _stmtCacheOtherEntries = otherEntries;
      _stmtCacheOtherPkr = otherPkr;
      _stmtCacheAnyFx = anyFx;
      _stmtCacheCur = stmtCur;
      _stmtCacheAging = aging;
    }
    // Said only where the period has no line of them.
    final posted =
        lines.isEmpty ? ledgerRows(history, onPaper: onPaper).length : 0;
    final closing = lines.isEmpty ? opening : lines.last.balance;
    final totalDebit = money2(lines.fold<num>(0, (a, l) => a + l.debit));
    final totalCredit = money2(lines.fold<num>(0, (a, l) => a + l.credit));
    final fx = party != null && anyFx
        ? FxStatement(stmtCur, fxOpening, lines,
            otherEntries: otherEntries,
            otherPkr: otherPkr,
            otherOpeningPkr: party.openingPkr,
            hiddenGain: fxHidden)
        : null;
    final fxToPost = fx == null ? 0 : fx.gain - fxPosted;
    // "SAR as recorded" is a choice only while the whole account is in
    // SAR; chosen for one period or party, it falls back to PKR on
    // another where it is not.
    final recorded =
        fx != null && fx.whole ? '${fx.currency}$_asRecorded' : '';
    final printChoice =
        _printCur.endsWith(_asRecorded) && _printCur != recorded
            ? 'PKR'
            : _printCur;
    final printAtRate = printChoice != 'PKR' && printChoice != recorded;
    final printRate =
        printAtRate ? (double.tryParse(_printRate.text.trim()) ?? 0) : 0.0;
    // Until the rate is typed the paper stays in rupees.
    final printCur = printChoice == recorded
        ? stmtCur
        : printRate > 0
            ? printChoice
            : 'PKR';
    // A paper in rupees says rupees only; the screen keeps both.
    final paperFx = printCur == fx?.currency ? fx : null;
    // Owner, 20 Dec: the CEO and the Accounts & Finance Manager may
    // change an entry from the statement; every other reader opens
    // and downloads only.
    final me = ref.watch(staffSelfProvider).value;
    final canEditEntries = canEditStatementEntries(
      isCeo: me?.department == Department.superAdmin,
      worksAccounts: me?.worksAccounts ?? false,
      staffRole: me?.role ?? '',
      finance: perms,
    );
    // Every ledger entry opens (owner, 20 Dec): invoice, voucher, receipt,
    // journal — whatever was added. A payment of several parts opens whole.
    void openLine(BuildContext context, StatementLine l) {
      final i = lines.indexOf(l);
      if (party == null || i < 0 || i >= lineRows.length) return;
      final row = lineRows[i];
      if (row.isShared) {
        showPaymentEntry(context, ref, row,
            from: EntryWords.fromStatementOf(party.name), balance: l.balance);
        return;
      }
      showStatementEntry(context,
          party: party, txn: row.first, line: l, canEdit: canEditEntries);
    }

    // The invoices the money of a line went on, each a door to it.
    Widget tagsOf(StatementLine l) => PaymentTags(l.tags,
        most: 3,
        also: [for (var i = 0; i < l.tags.length; i++) l.tagInCurrency(i)],
        onOpen: (number) => openPaidNumber(context, ref, number));

    return TablePageColumn(
      children: [
        // SectionToolbar (§2.19): the old Row (title + four export
        // buttons) overflowed at 390px; the toolbar stacks title
        // over a wrapping actions row when narrow. One primary —
        // Download statement; CSV / PDF-in-tab / Import are all
        // Outlined.
        SectionToolbar(
          title: widget.fixedParty != null
              ? 'Statement — ${widget.fixedParty!.name}'
              : widget.lockedType == 'agent'
                  ? 'Agent Statements'
                  : 'Account Statements',
          subtitle: party == null
              ? ''
              : '${party.code.isEmpty ? '' : '${party.code} · '}${party.name}'
                  '  ·  Statement period: ${_d.format(range.start)} to '
                  '${_d.format(range.end)}'
                  '${_range == null ? ' (all time)' : ''}',
          actions: [
            if (canEditEntries && perms.can('post'))
              OutlinedButton.icon(
                onPressed:
                    _importing ? null : () => _runImport(context),
                icon: const Icon(Icons.upload_file, size: 16),
                label: Text(
                    _importing ? 'Importing…' : 'Import Visa Entries'),
              ),
            if (party != null &&
                party.type == 'vendor' &&
                canCost(ref.watch(staffSelfProvider).value, 'view'))
              OutlinedButton.icon(
                key: const ValueKey('statement-bill-trail'),
                icon: const Icon(Icons.link, size: 16),
                label: const Text('Bills and bookings'),
                onPressed: () => showVendorBillTrail(context,
                    vendorId: party.id, vendorName: party.name),
              ),
            if (party != null && perms.can('export')) ...[
              // Labelled, not icon-only: three export doors sit side
              // by side here (CSV / PDF in tab / Download), and an
              // unlabelled glyph made the operator guess which was
              // which.
              Tooltip(
                message: 'Download this statement as an Excel file',
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.table_view_outlined, size: 16),
                  label: const Text('Excel'),
                  onPressed: () => exportSheet(
                  // Slugged, like every other exportSheet caller:
                  // the raw party name produced extensionless files
                  // with spaces that some viewers refuse to open.
                  'statement-${party.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}.csv',
                  [
                    'Date', 'Voucher', 'Ref', 'Details', //
                    'Debit', 'Credit', 'Balance',
                    if (fx != null) ...[
                      fx.currency,
                      'Rate',
                      'Balance ${fx.currency}',
                      'Exchange gain or loss (Rs)',
                    ],
                  ],
                  [
                    [
                      'MavensFLY', 'Statement', party.code, party.name,
                      '${_d.format(range.start)} to ${_d.format(range.end)}',
                      'Generated ${_d.format(DateTime.now())}', '',
                      if (fx != null) ...['', '', '', ''],
                    ],
                    // The CSV says what the PDF says: opening row,
                    // lines, totals, closing and the aging buckets.
                    [
                      _d.format(range.start), 'Opening', '',
                      'Balance brought forward', '', '', '$opening',
                      if (fx != null) ...['', '', '${fx.opening}', ''],
                    ],
                    for (final l in lines)
                      [
                        _d.format(l.date),
                        l.voucherLabel,
                        l.ref,
                        l.detailsWithTags,
                        '${l.debit}',
                        '${l.credit}',
                        '${l.balance}',
                        if (fx != null) ...[
                          l.fx == null ? '' : '${l.fx}',
                          l.fx == null ? '' : '${l.fxRate}',
                          '${l.fxBalance ?? ''}',
                          '${l.fxDiff ?? ''}',
                        ],
                      ],
                    [
                      '', 'Totals', '', '${lines.length} vouchers',
                      '$totalDebit', '$totalCredit', '$closing',
                      if (fx != null) ...[
                        '${fx.billed - fx.paid}',
                        '',
                        '${fx.closing}',
                        '${fx.gain}',
                      ],
                    ],
                    [
                      '', 'Aging', '',
                      '0-30 / 31-60 / 61-90 / 90+',
                      '', '',
                      aging.join(' / '),
                    ],
                  ],
                  ),
                ),
              ),
              // The same statement, emailed to the party with its PDF.
              OutlinedButton.icon(
                key: const ValueKey('statement-send-email'),
                onPressed: () => showSendDocumentEmail(
                  context,
                  kind: party.isAgent
                      ? DocEmailKind.agentStatement
                      : DocEmailKind.customerStatement,
                  number: party.name,
                  to: party.email,
                  customerName: party.name,
                  periodText:
                      '${_d.format(range.start)} to ${_d.format(range.end)}',
                  // The e-mail can only call it "Balance due": what we
                  // owe a vendor is left to the statement it carries.
                  dueText: closing > 0 && party.isReceivable
                      ? formatPkr(closing)
                      : '',
                  fileTitle: 'statement-${party.name}',
                  buildPdf: () => buildPartyStatementPdfBytes(
                    party: party,
                    subHead: subHeadNameOf(ref, party),
                    from: range.start,
                    to: range.end,
                    scopeLabel:
                        _scopeLabel,
                    opening: opening,
                    lines: lines,
                    aging: aging,
                    docSettings: ref.read(docSettingsProvider).value,
                    fx: paperFx,
                    printCurrency: printCur,
                    printRate: printRate,
                  ),
                ),
                icon: const Icon(Icons.outgoing_mail, size: 16),
                label: const Text('Send by email'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('statement-whatsapp'),
                onPressed: () => sendOnWhatsapp(
                  context,
                  phone: party.phone,
                  label: 'Statement of ${party.name}',
                  message: 'Assalam o Alaikum ${party.name},\n'
                      'Your statement from ${_d.format(range.start)} to '
                      '${_d.format(range.end)} is attached.'
                      '${closing > 0 ? ' Balance ${party.isReceivable ? 'due' : 'payable to you'}: ${formatPkr(closing)}.' : ''}'
                      '${closing < 0 && party.isReceivable ? ' Balance in your favour: ${formatPkr(-closing)}.' : ''}'
                      '\nThank you, MavensFLY.',
                  filename: 'statement-${party.name}.pdf',
                  buildPdf: () => buildPartyStatementPdfBytes(
                    party: party,
                    subHead: subHeadNameOf(ref, party),
                    from: range.start,
                    to: range.end,
                    scopeLabel:
                        _scopeLabel,
                    opening: opening,
                    lines: lines,
                    aging: aging,
                    docSettings: ref.read(docSettingsProvider).value,
                    fx: paperFx,
                    printCurrency: printCur,
                    printRate: printRate,
                  ),
                ),
                icon: const Icon(Icons.chat_outlined, size: 16),
                label: const Text('Send on WhatsApp'),
              ),
              OutlinedButton.icon(
                // Through the guarded runner like every other PDF
                // button: a render failure here used to die as an
                // unhandled async error behind a dead-looking
                // button (audit N-2). Demoted from Filled.tonal:
                // Download statement is this view's one primary
                // (§2.19).
                onPressed: () => runPdfGuarded(
                  () => openPartyStatementPdfInTab(
                    party: party,
                    subHead: subHeadNameOf(ref, party),
                    from: range.start,
                    to: range.end,
                    scopeLabel:
                        _scopeLabel,
                    opening: opening,
                    lines: lines,
                    aging: aging,
                    docSettings:
                        ref.read(docSettingsProvider).value,
                    fx: paperFx,
                    printCurrency: printCur,
                    printRate: printRate,
                  ),
                  label: 'statement PDF',
                ),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('PDF in new tab'),
              ),
              FilledButton.icon(
                onPressed: () => runPdfGuarded(
                  () => downloadPartyStatementPdf(
                    party: party,
                    subHead: subHeadNameOf(ref, party),
                    from: range.start,
                    to: range.end,
                    scopeLabel:
                        _scopeLabel,
                    opening: opening,
                    lines: lines,
                    aging: aging,
                    docSettings:
                        ref.read(docSettingsProvider).value,
                    fx: paperFx,
                    printCurrency: printCur,
                    printRate: printRate,
                  ),
                  label: 'statement PDF',
                ),
                icon: const Icon(Icons.download_outlined, size: 17),
                label: const Text('Download statement'),
              ),
            ],
          ],
        ),
        if (party != null) ...[
          const SizedBox(height: AppSpace.sm),
          DocEmailHistory(
              kind: party.isAgent
                  ? DocEmailKind.agentStatement
                  : DocEmailKind.customerStatement,
              number: party.name),
        ],
        const SizedBox(height: AppSpace.sm),
        // Controls row.
        Wrap(
          spacing: AppSpace.sm2,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.fixedParty == null) ...[
              if (widget.lockedType.isEmpty)
              // The shared segmented filter (spec §3), same control
              // the Quotations and Bookings registers use. Customers
              // first: the business is B2C, and the daily screen must
              // not open on the historical agent book.
              // Vendors belong here too (owner, 22 Dec): a vendor's
              // statement/ledger had no door on this screen — only
              // Customers and B2B Agents were offered, so no vendor
              // statement could be taken out at all.
              SegmentedFilter(
                options: const [
                  SegmentedOption('Customers'),
                  SegmentedOption('B2B Agents'),
                  SegmentedOption('Vendors'),
                ],
                selectedIndex: switch (_type) {
                  'agent' => 1,
                  'vendor' => 2,
                  _ => 0,
                },
                onChanged: (i) => setState(() {
                  _type = const ['customer', 'agent', 'vendor'][i];
                  _partyId = null;
                }),
              ),
              SizedBox(
                width: 320,
                child: SearchPickerField(
                  key: const ValueKey('statement-party'),
                  label: switch (_type) {
                    'agent' => 'Agent',
                    'vendor' => 'Vendor',
                    _ => 'Customer',
                  },
                  hint: 'Search and choose '
                      '${switch (_type) {
                    'agent' => 'an agent',
                    'vendor' => 'a vendor',
                    _ => 'a customer',
                  }}',
                  value: _partyId,
                  options: [
                    for (final p in parties)
                      PickOption(
                          p.id, p.enabled ? p.name : '${p.name} (disabled)',
                          subtitle: p.phone, tag: p.code),
                  ],
                  onChanged: (v) => setState(() => _partyId = v),
                ),
              ),
            ],
            // Print in rupees, as the entries were recorded, or in
            // another currency at a typed rate.
            SizedBox(
              width: recorded.isEmpty ? 130 : 200,
              child: DropdownButtonFormField<String>(
                key: const ValueKey('statement-print-currency'),
                initialValue: printChoice,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Print in', isDense: true),
                items: [
                  for (final c in <String>{
                    'PKR',
                    if (recorded.isNotEmpty) recorded,
                    for (final c
                        in ref.watch(fxCurrenciesProvider).value ??
                            const <FxCurrency>[])
                      c.code,
                    'SAR', 'USD', 'AED',
                  })
                    DropdownMenuItem(
                        value: c, child: Text(c, maxLines: 1)),
                ],
                onChanged: (v) => _pickPrintCurrency(v ?? 'PKR'),
              ),
            ),
            if (printAtRate)
              SizedBox(
                width: 190,
                child: TextField(
                  key: const ValueKey('statement-print-rate'),
                  controller: _printRate,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'ROE (PKR per 1 $printChoice)',
                    errorText: printRate > 0 ? null : 'Enter the rate',
                  ),
                ),
              ),
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<String>(
                key: ValueKey('statement-preset-$_preset'),
                initialValue: _preset,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Statement period', isDense: true),
                items: [
                  for (final e in kStatementPresets.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => _choosePreset(v ?? 'all'),
              ),
            ),
            for (final from in const [true, false])
              SizedBox(
                width: 160,
                child: InkWell(
                  key: ValueKey(from ? 'statement-from' : 'statement-to'),
                  onTap: () => _pickDay(from),
                  child: InputDecorator(
                    decoration: InputDecoration(
                        labelText: from ? 'From date' : 'To date',
                        isDense: true,
                        suffixIcon:
                            const Icon(Icons.event_outlined, size: 18)),
                    child: Text(_d.format((from ? _from : _to) ??
                        (from ? range.start : range.end))),
                  ),
                ),
              ),
            FilledButton.icon(
              key: const ValueKey('statement-apply'),
              onPressed: _from == null && _to == null
                  ? null
                  : () {
                      _from ??= range.start;
                      _to ??= range.end;
                      _applyDates();
                    },
              icon: const Icon(Icons.filter_alt_outlined, size: 16),
              label: const Text('Apply filter'),
            ),
            // The way back to the statements list.
            if (widget.fixedParty == null && party != null)
              OutlinedButton.icon(
                key: const ValueKey('statement-all'),
                onPressed: () => setState(() => _partyId = null),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: Text(switch (_type) {
                  'agent' => 'All agents',
                  'vendor' => 'All vendors',
                  _ => 'All customers',
                }),
              ),
            OutlinedButton.icon(
              key: const ValueKey('statement-reset'),
              onPressed: () => setState(() {
                _range = null;
                _from = null;
                _to = null;
                _preset = 'all';
                _service = '';
              }),
              icon: const Icon(Icons.restart_alt, size: 16),
              label: const Text('Reset'),
            ),
            // Explicit selected colours: the console chipTheme sets
            // no selectedColor, so a selected chip fell back to
            // Material's muted grey container next to the ice-filled
            // segmented pills (VISUAL-FIXES R2-4 pattern). Ice fill +
            // white label/check when on, theme default when off.
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<String>(
                key: const ValueKey('statement-service'),
                initialValue: _service,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Service', isDense: true),
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('All services')),
                  for (final c in kServiceCategories.entries)
                    DropdownMenuItem(value: c.key, child: Text(c.value)),
                ],
                onChanged: (v) => setState(() => _service = v ?? ''),
              ),
            ),
            const InfoHint(
                'Scopes the statement to visa-department vouchers. '
                'Receipts, payments and journals with no department '
                'stay included either way — money received settles '
                'the whole account, not one department, and dropping '
                'them would show sales with none of the payments '
                'against them.'),
          ],
        ),
        if (fx != null && !fx.whole)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(_whyNotRecorded(fx, range.end),
                key: const ValueKey('statement-print-why'),
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
        const SizedBox(height: AppSpace.md),
        if (party == null)
          // The statements list (owner, 20 Dec): every customer or
          // B2B agent account, its balance and entry count, one tap
          // to its statement. The search picker above still works.
          Expanded(
            child: parties.isEmpty
                ? EmptyState.noneExist(
                    icon: Icons.description_outlined,
                    title: switch (_type) {
                      'agent' => 'No travel agents yet',
                      'vendor' => 'No vendors yet',
                      _ => 'No customers yet',
                    },
                    message: switch (_type) {
                      'agent' => 'Agent accounts are made in Travel '
                          'Agents; their statements appear here.',
                      'vendor' => 'Vendor accounts are made in Vendors; '
                          'their statements and ledgers appear here.',
                      _ => 'Customer accounts appear here once they '
                          'are made.',
                    },
                  )
                : ListView.separated(
                    key: const ValueKey('statement-party-list'),
                    itemCount: parties.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final p = parties[i];
                      final bal = listBalances[p.id] ?? p.openingPkr;
                      final entries = listEntries[p.id] ?? 0;
                      return Container(
                        decoration: BoxDecoration(
                          color: cc.surface,
                          borderRadius:
                              BorderRadius.circular(AppRadius.md),
                          border: Border.all(color: cc.line),
                          boxShadow: AppShadows.e1,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: ListTile(
                            key: ValueKey('statement-party-${p.id}'),
                            dense: true,
                            onTap: () =>
                                setState(() => _partyId = p.id),
                            leading: CircleAvatar(
                              radius: 16,
                              backgroundColor: cc.ink100,
                              child: Text(
                                  p.name.isEmpty ? '?' : p.name[0],
                                  style: AppType.h3(color: cc.ink800)
                                      .copyWith(fontSize: 13)),
                            ),
                            title: Text(
                                p.enabled ? p.name : '${p.name} (disabled)',
                                style:
                                    AppType.h3().copyWith(fontSize: 14)),
                            subtitle: Text(
                                [
                                  if (p.code.isNotEmpty) p.code,
                                  if (p.phone.isNotEmpty) p.phone,
                                  '$entries '
                                      '${entries == 1 ? 'entry' : 'entries'}',
                                  'tap for statement',
                                ].join(' · '),
                                // Two lines on a phone: one line cut
                                // the count and the hint ("… 0 entries · ta…").
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.bodySmall()
                                    .copyWith(fontSize: 11)),
                            trailing: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.end,
                              mainAxisAlignment:
                                  MainAxisAlignment.center,
                              children: [
                                Text('Rs ${_rs(bal.abs())}',
                                    softWrap: false,
                                    style: AppType.h3().copyWith(
                                        fontSize: 15,
                                        color: bal > 0
                                            ? (p.isReceivable
                                                ? cc.success
                                                : cc.error)
                                            : AppColors.textTertiary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures()
                                        ])),
                                Text(
                                    partyBalanceWords(p.isReceivable, bal),
                                    style: AppType.bodySmall()
                                        .copyWith(fontSize: 10)),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          )
        else ...[
          // The account on screen, named like a document: who, which
          // book, what period, and whether this reader may change
          // entries or only open and download them.
          Container(
            key: const ValueKey('statement-party-banner'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg, vertical: AppSpace.smd),
            decoration: BoxDecoration(
              gradient: AppColors.inkGradient,
              borderRadius: BorderRadius.circular(AppRadius.md),
              boxShadow: AppShadows.e1,
            ),
            child: Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: Colors.white.withValues(alpha: .14),
                  child: Text(party.name.isEmpty ? '?' : party.name[0],
                      style: AppType.h3(color: Colors.white)),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(party.name,
                        style: AppType.h3(color: Colors.white)
                            .copyWith(fontSize: 17)),
                    Text(
                        [
                          party.isAgent
                              ? 'B2B Travel Agent'
                              : party.type == 'vendor'
                                  ? 'Vendor'
                                  : 'Customer',
                          if (party.code.isNotEmpty) party.code,
                          if (party.phone.isNotEmpty) party.phone,
                        ].join('  ·  '),
                        style: AppType.bodySmall(
                                color: AppColors.textOnDarkFaint)
                            .copyWith(fontSize: 11.5)),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(color: AppColors.heroTileLine),
                  ),
                  child: Text(
                      canEditEntries
                          ? 'Tap an entry to open or edit it'
                          : 'Tap an entry to open or download it',
                      style: AppType.bodySmall(color: Colors.white)
                          .copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.md),
          // The four figures used to sit in StatCards ABOVE the
          // table: an operator reading line 40 could not see the
          // Closing balance without scrolling up (§2.19). They now
          // live in the sticky footer under the table (below) —
          // same folds, always on screen.
          // The shared table (spec §3): sticky header, "Showing
          // X–Y of Z" pager, right-aligned tabular money. The old
          // hand-rolled list had no header row at all — on a long
          // statement the operator scrolled into bare numbers with
          // nothing naming the columns. The table's own search only
          // filters what is DISPLAYED; the CSV/PDF exports above
          // still carry every line, exactly as before.
          PartyWaitingInvoices(party: party),
          if (waits.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Text(waits,
                  key: const ValueKey('statement-waiting-approval'),
                  style: AppType.bodySmall(color: cc.warning)),
            ),
          Expanded(
            child: AppTable<StatementLine>(
              rows: lines,
              onOpen: (l) => openLine(context, l),
              actionsWidth: 96,
              rowActions: (ctx, l) => [
                // On a phone's card a column has half of the line, too short
                // for a number with its amount; here is the whole of it.
                if (l.tags.isNotEmpty && appTableOnPhone(ctx))
                  Container(
                      width: double.infinity,
                      padding: const EdgeInsets.only(top: AppSpace.sm),
                      child: tagsOf(l)),
                IconButton(
                  key: ValueKey('statement-open-${l.ref}'),
                  iconSize: 17,
                  tooltip: canEditEntries
                      ? 'Open / edit entry'
                      : 'Open entry',
                  icon: Icon(Icons.open_in_new_outlined,
                      color: cc.ink500),
                  onPressed: () => openLine(ctx, l),
                ),
              ],
              rowId: (l) =>
                  '${l.date.millisecondsSinceEpoch}|${l.ref}|'
                  '${l.debit}|${l.credit}|${l.balance}',
              searchHint: 'Search vouchers',
              pageSize: 25,
              stickyHeader: true,
              emptyTitle: history.isNotEmpty
                  ? 'No transactions in this period'
                  : waits.isEmpty
                      ? 'No transactions yet'
                      : 'No approved entry yet',
              emptyHint: history.isEmpty
                  ? '${waits.isEmpty ? 'Nothing has ever been posted to ${party.name}\'s account. ' : ''}'
                      // What waits for approval is said above the table.
                      '${waitingHint(party, ref.watch(pendingLedgerInvoicesProvider), const [])}'
                  : '${party.name} has $posted posted '
                      'entr${posted == 1 ? 'y' : 'ies'} between '
                      '${_d.format(_firstEntry!)} and '
                      '${_d.format(lastEntry!)}. Choose All time, or dates '
                      'that cover them'
                      '${_service.isEmpty ? '' : ', or All services'}.',
              columns: [
                AppColumn<StatementLine>(
                  id: 'date',
                  label: 'Date',
                  width: 86,
                  text: (l) => _d.format(l.date),
                  sortKey: (l) => l.date,
                ),
                AppColumn<StatementLine>(
                  id: 'voucher',
                  label: 'Voucher',
                  width: 120,
                  text: (l) => l.voucherLabel,
                  cell: (ctx, l) => Text(l.voucherLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodyDense(
                              color: cc.textPrimary)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
                AppColumn<StatementLine>(
                  id: 'invoice',
                  label: 'Invoice no.',
                  width: 170,
                  text: (l) => l.invoiceNo.isEmpty ? l.ref : l.invoiceNo,
                ),
                AppColumn<StatementLine>(
                  id: 'passenger',
                  label: 'Passenger / details',
                  flex: 3,
                  // Room for a tag: an invoice's number with its amount. With
                  // it the table still fits a laptop's whole window.
                  minWidth: 244,
                  // The search finds a payment by each of its invoices.
                  text: (l) => l.passenger.isEmpty
                      ? l.detailsWithTags
                      : l.passenger,
                  cell: (ctx, l) {
                    final phone = appTableOnPhone(ctx);
                    final words = Tooltip(
                      message: l.details,
                      waitDuration: const Duration(milliseconds: 400),
                      child: Text(
                          l.passenger.isNotEmpty
                              ? l.passenger
                              : l.payment
                                  ? _besideItsTags(l.details)
                                  : l.details.split('\n').first,
                          // How it came, its reference and who paid.
                          maxLines: l.tags.isEmpty
                              ? 2
                              : phone
                                  ? 5
                                  : 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodyDense(color: cc.textPrimary)),
                    );
                    final under = [
                      if (l.wholePkr != 0) l.partOfWords(),
                      if (l.note.isNotEmpty) l.note,
                    ];
                    if (l.tags.isEmpty && under.isEmpty) return words;
                    return Padding(
                      padding: EdgeInsets.symmetric(vertical: phone ? 0 : 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          words,
                          if (!phone && l.tags.isNotEmpty) ...[
                            const SizedBox(height: AppSpace.xs),
                            tagsOf(l),
                          ],
                          for (final said in under)
                            Padding(
                              padding: const EdgeInsets.only(top: AppSpace.xs),
                              child: Text(said,
                                  style: AppType.bodySmall(
                                      color: cc.textSecondary)),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                AppColumn<StatementLine>(
                  id: 'service',
                  label: 'Service',
                  width: 110,
                  text: (l) => l.service,
                  // A payment may be for several services: each on a line of
                  // its own, and all of them where the pointer rests.
                  cell: (ctx, l) => Tooltip(
                    message: l.service.replaceAll(' · ', '\n'),
                    child: Text(l.service.replaceAll(' · ', '\n'),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodyDense(color: cc.textPrimary)),
                  ),
                ),
                AppColumn<StatementLine>(
                  id: 'debit',
                  label: 'Debit',
                  numeric: true,
                  width: 110,
                  text: (l) => l.debit == 0 ? '' : _rs(l.debit),
                  sortKey: (l) => l.debit,
                ),
                AppColumn<StatementLine>(
                  id: 'credit',
                  label: 'Credit',
                  numeric: true,
                  width: 110,
                  text: (l) => l.credit == 0 ? '' : _rs(l.credit),
                  sortKey: (l) => l.credit,
                  // Money in stays green, as the old list had it —
                  // the desk reads direction by colour before it
                  // reads the digits.
                  cell: (ctx, l) => Text(
                      l.credit == 0 ? '' : _rs(l.credit),
                      style: AppType.bodyDense(color: cc.success)
                          .copyWith(fontFeatures: const [
                        FontFeature.tabularFigures()
                      ])),
                ),
                // Beside the two it comes from: on a laptop the last column
                // stands beyond the edge, and this one is read line by line.
                AppColumn<StatementLine>(
                  id: 'balance',
                  label: 'Balance',
                  numeric: true,
                  width: 120,
                  text: (l) => _rs(l.balance),
                  sortKey: (l) => l.balance,
                  cell: (ctx, l) => Text(_rs(l.balance),
                      style: AppType.bodyDense(
                              color: cc.textPrimary)
                          .copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                            FontFeature.tabularFigures()
                          ])),
                ),
                AppColumn<StatementLine>(
                  id: 'payref',
                  label: 'Payment ref',
                  width: 168,
                  text: (l) => l.payRef,
                  // The bank's reference goes under the number: on one line
                  // it was cut, and it is what a payment is looked up by.
                  cell: (ctx, l) => Text(l.payRef,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodyDense(color: cc.textPrimary)),
                ),
                if (fx != null) ...[
                  AppColumn<StatementLine>(
                    id: 'fx',
                    label: fx.currency,
                    numeric: true,
                    width: 100,
                    text: (l) => l.fxPosting
                        ? 'Exchange'
                        : l.fx == null
                            ? 'Rs only'
                            : _rs(l.fx!),
                    sortKey: (l) => l.fx ?? 0,
                    cell: (ctx, l) => Tooltip(
                      message: l.fx == null
                          ? 'Recorded in rupees only: not in the '
                              '${fx.currency} figures'
                          : 'At Rs ${l.fxRate} per ${fx.currency} 1',
                      child: Text(
                          l.fxPosting
                              ? 'Exchange'
                              : l.fx == null
                                  ? 'Rs only'
                                  : _rs(l.fx!),
                          style: AppType.bodyDense(
                                  color: l.fx == null
                                      ? cc.textTertiary
                                      : l.fx! < 0
                                          ? cc.success
                                          : cc.textPrimary)
                              .copyWith(fontFeatures: const [
                            FontFeature.tabularFigures()
                          ])),
                    ),
                  ),
                  AppColumn<StatementLine>(
                    id: 'fxBalance',
                    label: '${fx.currency} balance',
                    numeric: true,
                    width: 120,
                    text: (l) => _rs(l.fxBalance ?? 0),
                    sortKey: (l) => l.fxBalance ?? 0,
                    cell: (ctx, l) => Text(_rs(l.fxBalance ?? 0),
                        style: AppType.bodyDense(color: cc.textPrimary)
                            .copyWith(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                  ),
                  AppColumn<StatementLine>(
                    id: 'fxDiff',
                    label: 'Rate gain / loss',
                    numeric: true,
                    width: 130,
                    text: (l) => l.fxDiff == null
                        ? ''
                        : l.fxDiff! < 0
                            ? 'Loss ${_n.format(-l.fxDiff!)}'
                            : 'Gain ${_n.format(l.fxDiff!)}',
                    sortKey: (l) => l.fxDiff ?? 0,
                    cell: (ctx, l) => l.fxDiff == null
                        ? const SizedBox.shrink()
                        : Tooltip(
                            message: 'Settled at Rs ${l.fxRate} per '
                                '${fx.currency} 1, against the average rate '
                                'these ${fx.currency} were billed or paid at',
                            child: Text(
                                l.fxDiff! < 0
                                    ? 'Loss ${_n.format(-l.fxDiff!)}'
                                    : 'Gain ${_n.format(l.fxDiff!)}',
                                style: AppType.bodyDense(
                                        color: l.fxDiff! < 0
                                            ? cc.error
                                            : cc.success)
                                    .copyWith(
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ])),
                          ),
                  ),
                ],
              ],
            ),
          ),
          // Sticky totals footer (§2.19): pinned under the table
          // with the builder bar's upward e2 shadow, so Opening /
          // Invoiced / Received-or-Paid / Closing stay visible at
          // any scroll depth. Same folds the StatCards read.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg, vertical: AppSpace.smd),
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
            child: Wrap(
              spacing: AppSpace.xl,
              runSpacing: AppSpace.sm,
              children: [
                _totalStat('Opening', 'Rs ${_rs(opening)}'),
                _totalStat('Invoiced', 'Rs ${_rs(totalDebit)}'),
                _totalStat(
                    party.isReceivable ? 'Received' : 'Paid',
                    'Rs ${_rs(totalCredit)}'),
                _totalStat('Closing', 'Rs ${_rs(closing)}',
                    strong: true,
                    // An advance, in the words of the list of accounts.
                    note: closing < 0
                        ? partyBalanceWords(party.isReceivable, closing)
                        : ''),
                if (fx != null) ...[
                  _totalStat('Billed in ${fx.currency}',
                      '${fx.currency} ${_rs(fx.billed)}'),
                  _totalStat(
                      '${party.isReceivable ? 'Received' : 'Paid'} in ${fx.currency}',
                      '${fx.currency} ${_rs(fx.paid)}'),
                  _totalStat('Closing in ${fx.currency}',
                      '${fx.currency} ${_rs(fx.closing)}',
                      strong: true),
                  _totalStat(
                      fx.gain < 0 ? 'Exchange loss' : 'Exchange gain',
                      'Rs ${_n.format(fx.gain.abs())}'),
                ],
              ],
            ),
          ),
          if (fx != null && (fx.gain != 0 || fxPosted != 0))
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(
                  'Exchange ${fx.gain < 0 ? 'loss' : 'gain'} of Rs '
                  '${_n.format(fx.gain.abs())} in this period: the '
                  '${party.isReceivable ? '${fx.currency} received came to ${fx.gain < 0 ? 'fewer' : 'more'} rupees than they were billed for. ' : '${fx.currency} settled cost ${fx.gain < 0 ? 'more' : 'fewer'} rupees than they were billed for. '}'
                  '${fxPosted == 0 ? '' : 'Posted to the ledger so far: Rs ${_n.format(fxPosted.abs())} ${fxPosted < 0 ? 'loss' : 'gain'}. '}'
                  '${fxToPost == 0 ? 'All of it is posted.' : 'Still to post: Rs ${_n.format(fxToPost.abs())} ${fxToPost < 0 ? 'loss' : 'gain'}; until then it stays inside the rupee closing balance.'} '
                  'It is not printed on the ${party.isReceivable ? 'customer' : 'vendor'}\'s PDF.',
                  key: const ValueKey('statement-fx-gain'),
                  style: AppType.bodySmall(color: cc.textSecondary)),
            ),
          if (fx != null && fxToPost != 0 && canEditEntries && perms.can('post'))
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const ValueKey('statement-fx-post'),
                  icon: const Icon(Icons.currency_exchange, size: 18),
                  label: Text('Post exchange '
                      '${fxToPost < 0 ? 'loss' : 'gain'} of Rs '
                      '${_n.format(fxToPost.abs())}'),
                  onPressed: () => _postFx(party, fxToPost, range),
                ),
              ),
            ),
          if (fx != null && fx.pkrOnly > 0)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(
                  '${fx.pkrOnly} '
                  '${fx.pkrOnly == 1 ? 'entry in this period was' : 'entries in this period were'} '
                  'recorded in rupees only (Rs ${_rs(fx.pkrOnlyPkr)}) and '
                  '${fx.pkrOnly == 1 ? 'is' : 'are'} not in the '
                  '${fx.currency} figures. Enter the ${fx.currency} amount '
                  'and rate on a ${party.isReceivable ? 'receipt' : 'vendor payment'} to keep the two in step.',
                  key: const ValueKey('statement-fx-note'),
                  style: AppType.bodySmall(color: cc.warning)),
            ),
        ],
      ],
    );
  }

  /// One figure in the sticky totals footer: letterspaced label
  /// over a tabular value; [strong] (Closing) steps up a size.
  Widget _totalStat(String label, String value,
          {bool strong = false, String note = ''}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (final words in [label, if (note.isNotEmpty) ' · $note'])
              Text(words.toUpperCase(),
                  style: AppType.eyebrow(color: cc.textTertiary)
                      .copyWith(fontSize: 9.5, letterSpacing: 1.4)),
          ]),
          Text(value,
              style: AppType.h3().copyWith(
                  fontSize: strong ? 18 : 15,
                  fontFeatures: const [
                    FontFeature.tabularFigures()
                  ])),
        ],
      );

  /// Busy-guarded entry to the import: the button disables while a
  /// run is in flight so two concurrent runs can never race the
  /// dedupe check into duplicate sale vouchers (audit H-14).
  Future<void> _runImport(BuildContext context) async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      await _importVisaEntries(context);
    } catch (_) {
      // Was try/finally with no catch: a failure before the per-row
      // loop (e.g. seeding) propagated unhandled — the operator saw
      // "Importing… please wait" and then nothing at all (audit
      // P-06).
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: const Text('Import did not finish — nothing '
                'was posted for the rows it had not reached. '
                'Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// Bulk-imports visa sale entries from CSV, one voucher per
  /// passenger — columns: Date, Party, Passenger, Passport No,
  /// Visa Type, Ref, Amount. Party is matched by name against
  /// existing customers/agents.
  Future<void> _importVisaEntries(BuildContext context) async {
    const headers = [
      'Date', 'Party', 'Passenger', 'Passport No', //
      'Visa Type', 'Ref', 'Amount'
    ];
    final proceed = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        // Light sectioning (close-out): icon-chip title in the
        // console dialog grammar; the dialog stays short and
        // single-purpose (simplicity standard) — no new fields.
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: cc.gold100,
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
            child: Icon(Icons.upload_file_outlined,
                size: 17, color: cc.gold600),
          ),
          const SizedBox(width: AppSpace.sm),
          const Expanded(child: Text('Import Visa Entries (bulk)')),
        ]),
        content: SizedBox(
          width: dialogWidth(context, 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'CSV columns, in this order:\n'
                  'Date (dd/mm/yyyy) · Party (existing customer/agent '
                  'name) · Passenger · Passport No · Visa Type · Ref '
                  '(optional) · Amount (PKR)\n\n'
                  'Each row posts one Sale voucher to the Visas '
                  'department with the passenger named in the details '
                  '— exactly what the statement prints.',
                  style: AppType.bodySmall()),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          TextButton.icon(
            onPressed: () => Navigator.pop(context, 'template'),
            icon: const Icon(Icons.download, size: 16),
            label: const Text('Download template'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, 'pick'),
            icon: const Icon(Icons.upload_file, size: 16),
            label: const Text('Choose CSV'),
          ),
        ],
      ),
    );
    if (proceed == 'template') {
      await exportSheet('visa-entries-template', headers, [
        [
          '14/07/2026',
          'Al Noor Travels',
          'Muhammad Ahmed',
          'AB1234567',
          'UAE 30 days',
          'INV-1001',
          '32000'
        ],
      ]);
      return;
    }
    if (proceed != 'pick') return;

    final rows = await pickCsvRows();
    if (rows == null || rows.isEmpty) return;
    var start = 0;
    if (rows.first
        .join(',')
        .toLowerCase()
        .contains('date')) {
      start = 1; // skip header row
    }

    final parties = (ref.read(partiesProvider).value ?? const [])
        .where((p) => p.enabled && p.type != 'vendor')
        .toList(growable: false);
    Party? findParty(String name) {
      final n = name.trim().toLowerCase();
      for (final p in parties) {
        if (p.name.trim().toLowerCase() == n) return p;
      }
      return null;
    }

    DateTime? parseDate(String s) {
      final t = s.trim();
      for (final f in ['dd/MM/yyyy', 'd/M/yyyy', 'yyyy-MM-dd']) {
        try {
          return DateFormat(f).parseStrict(t);
        } catch (_) {/* next format */}
      }
      return null;
    }

    final perms = ref.read(finPermsProvider);
    final repo = ref.read(adminRepoProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Importing ${rows.length - start} visa '
              'entries — please wait.'),
          duration: const Duration(seconds: 30)));
    }
    try {
      await seedDefaultAccounts();
    } catch (_) {
      // Seeding ran outside any try: a throw here killed the import
      // silently after the "please wait" message (audit P-06; the
      // voucher dialog fixed the same shape in F-5).
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: const Text('Import did not start — the '
                'accounts could not be prepared. Nothing was '
                'posted; please try again.')));
      }
      return;
    }
    final tally = ImportTally();
    final db = FirebaseFirestore.instance;
    for (var i = start; i < rows.length; i++) {
      final r = rows[i];
      String cell(int idx) => idx < r.length ? r[idx].trim() : '';
      final rowNo = i + 1;
      final date = parseDate(cell(0));
      final party = findParty(cell(1));
      final passenger = cell(2);
      final passport = cell(3);
      final visaType = cell(4);
      final refNo = cell(5);
      final amount = parsePkr(cell(6));
      if (date == null) {
        tally.errors.add('Row $rowNo: invalid date "${cell(0)}"');
        continue;
      }
      if (party == null) {
        tally.errors.add('Row $rowNo: party "${cell(1)}" not found — '
            'create the customer/agent first');
        continue;
      }
      if (amount == null || amount <= 0) {
        tally.errors.add('Row $rowNo: invalid amount "${cell(6)}"');
        continue;
      }
      final txn = FinTxn(
        voucher: VoucherType.sale,
        date: date,
        debitAccountId: kAccountsReceivableId,
        creditAccountId: salesAccountFor('visas'),
        amountPkr: amount,
        partyId: party.id,
        dept: 'visas',
        description: [
          if (passenger.isNotEmpty) passenger,
          if (passport.isNotEmpty) 'PP $passport',
          if (visaType.isNotEmpty) visaType,
        ].join(' · '),
        // A reference derived from the ROW, not from the clock. The old
        // fallback was `MF-IMP-<today>-<row number>`, so the same row
        // imported tomorrow got a different reference and could never
        // be recognised — and nothing checked anyway.
        refNo: refNo.isEmpty
            ? stableImportRef('MF-IMP', [
                cell(0), cell(1), passenger, passport, visaType, cell(6),
              ])
            : refNo,
        createdBy: perms.email,
        approved: perms.can('approve'),
      );
      try {
        // Re-importing a 400-row sheet used to post 800 vouchers:
        // revenue doubled, 400 customers' AR doubled, aging doubled,
        // and nothing on screen to say it had happened before.
        if (await ledgerRefExists(db, txn.refNo, VoucherType.sale)) {
          tally.alreadyIn++;
          continue;
        }
        // Deterministic id (audit P-02): two operators importing the
        // same sheet at once write the same document per row instead
        // of doubling the ledger.
        await repo.saveDoc(
            'finTxns', autoVoucherDocId(txn.refNo, VoucherType.sale),
            txn.toMap(),
            logAs: 'Visa import ${txn.refNo} — ${_rs(amount)}');
        tally.posted++;
      } catch (e) {
        tally.errors.add('Row $rowNo: save failed ($e)');
      }
    }
    final errors = tally.errors;

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: errors.isEmpty
                  ? cc.success.withValues(alpha: .1)
                  : cc.error.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
            child: Icon(
                errors.isEmpty
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                size: 17,
                color: errors.isEmpty ? cc.success : cc.error),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
              child: Text('Import finished — ${tally.summary}')),
        ]),
        content: SizedBox(
          width: dialogWidth(context, 460),
          child: errors.isEmpty
              ? Text(
                  perms.can('approve')
                      ? 'All entries are live in the ledger and the '
                          'visa statements.'
                      : 'Entries are posted as PENDING — a finance '
                          'admin must approve them before they count.',
                  style: AppType.bodySmall())
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final e in errors)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(e,
                              style: AppType.bodySmall(
                                  color: cc.error)),
                        ),
                    ],
                  ),
                ),
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done')),
        ],
      ),
    );
  }
}

Widget _entrySection(String label) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.lg, bottom: AppSpace.sm),
      child: Text(label, style: AppType.eyebrow(color: cc.textTertiary)),
    );

/// A travel block (hotels / transport / flights) as readable lines:
/// every entered field, nothing dropped.
String _travelText(Object? value) {
  if (value is List) {
    return [
      for (final e in value)
        if (e is Map)
          [
            for (final kv in e.entries)
              if ('${kv.value}'.trim().isNotEmpty) '${kv.key}: ${kv.value}',
          ].join(' · ')
        else
          '$e',
    ].where((s) => s.isNotEmpty).join('\n');
  }
  if (value is Map) {
    return [
      for (final kv in value.entries)
        if ('${kv.value}'.trim().isNotEmpty) '${kv.key}: ${kv.value}',
    ].join(' · ');
  }
  return '$value';
}

/// The words the console itself writes on money received. Their paper says the
/// same in a sentence, with the bank's reference, which these words lost on
/// paper; what somebody typed on a voucher is printed as it was typed.
final _ownWords = RegExp(r'^Payment (?:MF-INV-\S+|on account) — ');

/// [words] of a payment where its tag and its number stand beside them: how it
/// came, its reference and who paid. A receipt on one invoice said the invoice
/// three times over, and the payer was cut off for it.
String _besideItsTags(String words) => words
    .split('\n')
    .first
    .replaceFirst(RegExp(r'^Payment MF-INV-\S+ — '), 'Payment received — ')
    .replaceFirst(RegExp(r' · Receipt MF-CRV-[0-9-]+'), '');

/// Riyals added up, without the hair that a computer leaves.
num _fx4(num v) => (v * 10000).round() / 10000;

/// Whether [t] is money that came in on a customer's or an agent's account,
/// or went out on a vendor's. The other way round it is a refund.
bool _isPayment(Party party, FinTxn t) =>
    t.voucher ==
    (party.isReceivable ? VoucherType.receipt : VoucherType.payment);

/// Opens one ledger entry from a statement (owner, 20 Dec): the
/// invoice, voucher, receipt or journal behind the line, whole.
/// Every reader may view and download it; only the CEO and the
/// Accounts & Finance Manager ([canEdit]) may change it from here.
void showStatementEntry(
  BuildContext context, {
  required Party party,
  required FinTxn txn,
  required StatementLine line,
  required bool canEdit,
  String? from,
}) {
  showDialog<void>(
    context: context,
    builder: (_) => _StatementEntryDialog(
        party: party, txn: txn, line: line, canEdit: canEdit, from: from),
  );
}

/// What [party]'s account comes to after [t], as his statement of all time
/// says it beside the line of [t]: in its order, a payment as one with all of
/// its money, and without a bill that was taken back and the entry that took it
/// back ([reversedCostPairs]). Added up entry by entry, a payment made before
/// such a correction seemed to leave the old bill open.
///
/// An entry of such a pair is on no line there; it says what the books came to
/// after it. Null when [t] does not count on this account. [papers] are the
/// receipts the screen holds ([paymentNumbersOnPaper]).
num? statementBalanceAfter(Party party, Iterable<FinTxn> ledger, FinTxn t,
        {Iterable<InvoiceDoc> papers = const []}) =>
    _onStatement(party, ledger, t, papers: papers)?.balance;

/// The line that [t] is on in that statement, alone or with the other parts of
/// its payment, what the line comes to, and the balance beside it.
({num signed, num balance})? _onStatement(
    Party party, Iterable<FinTxn> ledger, FinTxn t,
    {Iterable<InvoiceDoc> papers = const []}) {
  final mine = [
    for (final x in ledger)
      if (isLiveTxn(x) && x.partyId == party.id) x,
  ]..sort(compareEntryDisplay);
  final now = DateTime.now();
  final leftOut = reversedCostPairs(mine,
          until: DateTime(now.year, now.month, now.day + 1))
      .leftOut;
  final all = isReversedCostPair(t, leftOut);
  num balance = party.openingPkr;
  for (final row in ledgerRows([
    for (final x in mine)
      if (all || !isReversedCostPair(x, leftOut)) x,
  ], onPaper: paymentNumbersOnPaper(papers))) {
    final signed =
        row.txns.fold<num>(0, (a, x) => a + partySignedAmount(party, x));
    balance += signed;
    if (row.txns.any((x) => x.id == t.id)) {
      return (signed: money2(signed), balance: money2(balance));
    }
  }
  return null;
}

/// Opens the same whole entry from the General Ledger (owner,
/// 22 Dec): clicking an invoice, voucher, receipt or journal line
/// there opens that document whole, exactly as from a statement,
/// with the same download and edit role rules. Returns false when
/// the entry belongs to no party account (a plain expense or bank
/// journal), so the ledger keeps its own detail for those.
///
/// [balance] is the party's balance beside the line that was pressed, where
/// its list has one: the window says the same. Without it the window says what
/// the statement does ([statementBalanceAfter]).
bool showLedgerEntry(BuildContext context, WidgetRef ref, FinTxn txn,
    {num? balance}) {
  Party? party;
  for (final p in ref.read(partiesProvider).value ?? const <Party>[]) {
    if (p.id == txn.partyId) {
      party = p;
      break;
    }
  }
  if (party == null) return false;
  final docs = ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
  final byNumber = {
    for (final doc in docs)
      if (doc.kind == 'invoice') doc.number: doc,
  };
  final ledger = ref.read(finTxnsProvider).value ?? const <FinTxn>[];
  // The figures that stand on the statement: a part of a payment is there
  // inside the one line of the payment.
  final there = _onStatement(party, ledger, txn, papers: docs);
  final signed = there?.signed ?? partySignedAmount(party, txn);
  final me = ref.read(staffSelfProvider).value;
  showStatementEntry(
    context,
    party: party,
    txn: txn,
    // G5 (SCR-4): the activity line says this door was the ledger's.
    from: EntryWords.fromGeneralLedger,
    canEdit: canEditStatementEntries(
      isCeo: me?.department == Department.superAdmin,
      worksAccounts: me?.worksAccounts ?? false,
      staffRole: me?.role ?? '',
      finance: ref.read(finPermsProvider),
    ),
    line: StatementLine(
      date: txn.date,
      voucherLabel: statementVoucherLabel(party, txn),
      ref: txn.refNo,
      details: statementEntryDetails(txn, docs,
              costs: ref.read(costLinesProvider),
              fallback: statementVoucherLabel(party, txn))
          .join('\n'),
      invoiceNo: statementInvoiceText(txn, byNumber),
      passenger: txn.voucher == VoucherType.sale
          ? statementPassengers(byNumber[txn.refNo])
          : costPassengerNames(txn, docs, ref.read(costLinesProvider)),
      service: txn.dept == null ? '' : serviceCategoryLabel(txn.dept),
      payRef:
          txn.voucher == VoucherType.sale ? '' : statementPayRef(txn),
      debit: signed > 0 ? signed : 0,
      credit: signed < 0 ? -signed : 0,
      balance: balance ?? there?.balance ?? partyBalance(party, ledger),
    ),
  );
  return true;
}

class _StatementEntryDialog extends ConsumerWidget {
  const _StatementEntryDialog({
    required this.party,
    required this.txn,
    required this.line,
    required this.canEdit,
    this.from,
  });

  final Party party;
  final FinTxn txn;
  final StatementLine line;
  final bool canEdit;

  /// The opener's suffix for the activity line (G5; SCR-4): the General
  /// Ledger names itself; a statement's own rows name the party.
  final String? from;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = DateFormat('d MMM yyyy');
    final n = MoneyFormat();
    String rs(num v) => 'Rs ${n.format(v)}';
    // Nobody finds Rs 15,252 there when it stands in a line of Rs 200,000.
    String onStatement(num v) => v == 0
        ? '—'
        : (v - partySignedAmount(party, txn).abs()).abs() < 0.005
            ? rs(v)
            : '${rs(v)} · one line with the other parts of the payment';
    final accounts = {
      for (final a in ref.watch(finAccountsProvider).value ??
          const <FinAccount>[])
        a.id: a.name,
    };
    final docs = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final cost = staffCostDetails(txn, docs, ref.watch(costLinesProvider));
    final byNumber = {
      for (final doc in docs)
        if (doc.kind == 'invoice') doc.number: doc,
    };
    final invoiceNo = line.invoiceNo.isNotEmpty
        ? line.invoiceNo
        : statementInvoiceNo(txn, byNumber);
    // The entry's own paper before the invoice it is for: a receipt's line
    // carries its invoice's id too, and with the invoice loaded first the
    // window showed the invoice under the receipt's reference.
    InvoiceDoc? doc = docs.where((x) => x.number == txn.refNo).firstOrNull;
    for (final x in doc == null ? docs : const <InvoiceDoc>[]) {
      if ((txn.invoiceId != null && x.id == txn.invoiceId) ||
          (invoiceNo.isNotEmpty && x.number == invoiceNo)) {
        doc = x;
        break;
      }
    }
    // A vendor's bill is his bill, not the customer's invoice it is for.
    final costBill = txn.voucher == VoucherType.bill &&
        txn.refNo.contains('-COST-');
    // Nor is the entry that takes his bill back, which every change of a
    // cost writes: both offer his voucher. The customer's invoice carries
    // what we sell at, and stays in reach by its own name.
    final vendorsPaper = costBill || costBillRef(txn) != null;
    final bank = ref.watch(paymentSettingsProvider).value;
    final settings = ref.watch(docSettingsProvider).value;
    final detailLines = line.details
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    // The whole entry this row belongs to (Release 3, R-1): a journal's
    // other legs, a sale's tax line, a receipt's exchange line, a combined
    // receipt's shares. The window lists them all, Edit follows the
    // entry's route and Void takes them together, or refuses.
    final allTxns = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
    // The row as the ledger has it now: the window shows the entry as it
    // was opened, the actions act on the current row (money applied with
    // Excess Amount may have been taken off meanwhile).
    final current = allTxns.firstWhere((x) => x.id == txn.id, orElse: () => txn);
    final entry = ledgerEntryOf(current, allTxns, docs);
    final route = editRouteOf(entry);
    final from = this.from ?? EntryWords.fromStatementOf(party.name);
    final document = doc;
    // Watched here, not only read at a press: the actions read who is in
    // to decide whether a receipt's Paid may be lowered.
    final me = ref.watch(staffSelfProvider).value;
    // The paper of any part of a payment is that of the whole payment.
    final paper = doc == null ? null : receiptPaper(doc, docs, ledger: allTxns);
    // The heading names the kind of entry and its reference. A vendor's
    // bill whose number was an invoice's read "Invoice <number>" here.
    final type = document == null
        ? line.voucherLabel
        : document.kind == 'receipt'
            ? 'Receipt'
            : costBill
                ? 'Vendor bill'
                : txn.voucher == VoucherType.sale
                    ? 'Invoice'
                    : line.voucherLabel;
    // On a phone the reference stands on its own line, never broken
    // mid-token beside the type, in smaller letters where it is longer than
    // that line, and the tag sits under the heading; the window takes the
    // phone's width but for 12 px a side.
    final phone = MediaQuery.sizeOf(context).width < 560;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (phone) ...[
          Text(type, style: AppType.h2Page()),
          FittedBox(
            key: const ValueKey('statement-entry-number'),
            fit: BoxFit.scaleDown,
            child: Text(txn.refNo,
                key: const ValueKey('statement-entry-ref'),
                softWrap: false,
                style: AppType.h3().copyWith(fontSize: 15)),
          ),
        ] else
          Text('$type · ${txn.refNo}', style: AppType.h2Page()),
        Text(
            '${party.name}  ·  ${d.format(txn.date)}'
            '${doc != null && costBill ? '  ·  Against invoice ${doc.number}' : ''}'
            '${canEdit ? '' : '  ·  View only'}',
            style: AppType.bodySmall(color: cc.textSecondary)),
      ],
    );
    final tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: cc.ink100,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(line.voucherLabel,
          style: AppType.bodySmall(color: cc.ink800)
              .copyWith(fontWeight: FontWeight.w700, fontSize: 11)),
    );

    return AlertDialog(
      key: const ValueKey('statement-entry-dialog'),
      insetPadding: phone
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
          : null,
      title: phone
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [heading, const SizedBox(height: 6), tag],
            )
          : Row(children: [Expanded(child: heading), tag]),
      content: SizedBox(
        width: dialogWidth(context, 720),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (doc != null && doc.kind == 'receipt' && !txn.voided)
                ReadFirst(
                    partOfPaymentText(
                        doc, otherPartsOf(doc, docs, ledger: allTxns)),
                    key: const ValueKey('statement-entry-part-of')),
              // Owner, 20 Dec: click par popup mein poori detail —
              // Vendor side first (owner, 22 Dec): clicking a vendor
              // bill shows what the vendor is to be paid — bill
              // number, linked invoice, passengers, per-pax Riyal +
              // PKR — not only the invoice's selling side below.
              if (cost.isNotEmpty) ...[
                _entrySection('VENDOR COST — TO PAY'),
                for (final line in cost)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(line,
                        style: AppType.bodySmall()
                            .copyWith(
                                color: cc.textPrimary,
                                fontWeight: FontWeight.w700)),
                  ),
              ],
              // har entry type A-to-Z, jo kuch entered tha sab yahin.
              _entrySection('ENTRY'),
              DetailRow('Voucher', line.voucherLabel),
              DetailRow('Reference', txn.refNo),
              DetailRow('Date', d.format(txn.date)),
              DetailRow(
                  'Account',
                  '${party.name}'
                  '${party.code.isEmpty ? '' : ' · ${party.code}'}'
                  ' · ${party.type}'),
              if (party.phone.isNotEmpty)
                DetailRow('Account phone', party.phone),
              if (party.email.isNotEmpty)
                DetailRow('Account email', party.email),
              DetailRow(
                  'Narration',
                  cost.isNotEmpty ? cost.join('\n') : txn.narration),
              if (txn.serviceLabel.isNotEmpty)
                DetailRow('Service', txn.serviceLabel),
              if (txn.dept != null && txn.dept!.isNotEmpty)
                DetailRow('Department', serviceCategoryLabel(txn.dept)),
              DetailRow('Debit account',
                  '${accounts[txn.debitAccountId] ?? txn.debitAccountId}'
                  '  ·  ${rs(txn.amountPkr)}'),
              DetailRow('Credit account',
                  '${accounts[txn.creditAccountId] ?? txn.creditAccountId}'
                  '  ·  ${rs(txn.amountPkr)}'),
              DetailRow('Amount', rs(txn.amountPkr)),
              if (txn.currency != 'PKR' && txn.amountFx > 0)
                DetailRow('In ${txn.currency}',
                    '${txn.currency} ${n.format(txn.amountFx)} '
                    'at ${rateText(txn.fxRate)} = ${rs(txn.amountPkr)}'),
              // Release 3 (P12; SCR-2): the party's own statement rows only
              // when this line moves the party's account; a line that does
              // not has no debit, credit or balance of the party to show.
              if (partySignedAmount(party, txn) != 0) ...[
                DetailRow('Debit on statement', onStatement(line.debit)),
                DetailRow('Credit on statement', onStatement(line.credit)),
                DetailRow('Balance after', rs(line.balance)),
              ],
              if (line.payRef.isNotEmpty)
                DetailRow('Payment ref', line.payRef),
              if (txn.billId.isNotEmpty)
                DetailRow('Bill settled', txn.billId),
              if (txn.payGroup.isNotEmpty)
                DetailRow('Payment group', txn.payGroup),
              if (txn.attachmentName.isNotEmpty)
                DetailRow('Attachment', txn.attachmentName),
              DetailRow(
                  'Status',
                  txn.voided
                      ? 'Voided'
                      : txn.approved
                          ? 'Approved${txn.reconciled ? ' · Reconciled' : ''}'
                          : 'Pending approval'),
              // A corrected copy names the line it replaced, and the old
              // line its correction (D8); a voided line says who voided
              // it, when, and why.
              ...correctionRows(txn),
              if (txn.voided && voidedByLines(txn).isNotEmpty)
                DetailRow('Voided', voidedByLines(txn).join(' · ')),
              if (txn.createdBy.isNotEmpty)
                DetailRow('Entered by', txn.createdBy),
              if (txn.createdAt != null)
                DetailRow('Entered on', EntryWords.enteredOn(txn.createdAt!)),
              if (txn.details.isNotEmpty) ...[
                _entrySection('SERVICE DETAILS'),
                for (final f in txn.details) DetailRow(f.l, f.v),
              ],
              // Every line of the entry, the voided ones marked, with the
              // total: the successor of JOURNAL LEGS, for every kind.
              if (entry.lines.length > 1) EntryLinesSection(entry),
              if (doc != null) ...[
                _entrySection(doc.kind == 'receipt'
                    ? 'RECEIPT'
                    : cost.isNotEmpty
                        ? 'LINKED INVOICE (SELLING SIDE)'
                        : 'INVOICE'),
                DetailRow('Number', doc.number),
                DetailRow('Customer / agent', doc.customerName),
                if (doc.agencyName.isNotEmpty)
                  DetailRow('Agency', doc.agencyName),
                if (doc.phone.isNotEmpty) DetailRow('Phone', doc.phone),
                if (doc.email.isNotEmpty) DetailRow('Email', doc.email),
                DetailRow('Department',
                    serviceCategoryLabel(doc.dept)),
                if (doc.serviceCategory.isNotEmpty)
                  DetailRow('Service category', doc.serviceCategory),
                if (doc.bookingNumber.isNotEmpty)
                  DetailRow('Booking', doc.bookingNumber),
                if (doc.quotationNumber.isNotEmpty)
                  DetailRow('Quotation', doc.quotationNumber),
                if (doc.againstText.isNotEmpty)
                  DetailRow('Against invoice', doc.againstText),
                if (doc.payerName.isNotEmpty)
                  DetailRow('Paid by', doc.payerName),
                if (doc.paymentMethod != null &&
                    doc.paymentMethod!.isNotEmpty)
                  DetailRow('Payment method', doc.paymentMethod!),
                if (doc.receiptGroup.isNotEmpty)
                  DetailRow('Receipt group', doc.receiptGroup),
                if (doc.createdAt != null)
                  DetailRow('Issued on', d.format(doc.createdAt!)),
                if (paidOnOf(doc) case final on?)
                  DetailRow('Paid on', d.format(on)),
                if (doc.createdBy.isNotEmpty)
                  DetailRow('Issued by', doc.createdBy),
                if (doc.isForeign)
                  DetailRow('Currency',
                      '${doc.currency} at ${doc.fxRate}'
                      '${doc.rateSource.isEmpty ? '' : ' (${doc.rateSource})'}'),
                if (doc.notes.isNotEmpty) DetailRow('Notes', doc.notes),
                if (doc.terms.isNotEmpty) DetailRow('Terms', doc.terms),
                _entrySection('LINE ITEMS — FULL DETAIL'),
                for (final item in doc.items) ...[
                  LineItemHeading(
                      item.title,
                      '${item.qty} × ${rs(item.unitPkr)}'
                      '${item.unitFx > 0 ? ' (${doc.currency} ${n.format(item.unitFx)})' : ''}'
                      '  =  ${rs(item.totalPkr)}'),
                  for (final row in item.detailRows)
                    Padding(
                      padding:
                          const EdgeInsets.only(left: 12, bottom: 2),
                      child: Text(row,
                          style: AppType.bodySmall()
                              .copyWith(color: cc.textSecondary)),
                    ),
                ],
                _entrySection('CALCULATION'),
                DetailRow('Subtotal', rs(doc.subtotalPkr)),
                if (doc.discountPct > 0)
                  DetailRow('Discount %', '${doc.discountPct}%'),
                if (doc.discountTotalPkr > 0)
                  DetailRow('Discount', '− ${rs(doc.discountTotalPkr)}'),
                if (doc.marginPkr > 0)
                  DetailRow('Margin / service charges',
                      rs(doc.marginPkr)),
                if (doc.taxPkr > 0) DetailRow('Tax', rs(doc.taxPkr)),
                DetailRow('Grand total', rs(doc.totalPkr)),
                if (doc.isForeign)
                  DetailRow('Grand total (${doc.currency})',
                      '${doc.currency} ${n.format(doc.totalFx)}'),
                DetailRow('Paid', rs(doc.paidPkr)),
                DetailRow('Balance', rs(doc.balancePkr)),
                if (doc.isForeign)
                  DetailRow('Balance (${doc.currency})',
                      '${doc.currency} ${n.format(doc.balanceFx)}'),
                DetailRow('Status', doc.status),
                if (doc.travel.isNotEmpty) ...[
                  _entrySection('TRAVEL DETAILS'),
                  for (final e in doc.travel.entries)
                    DetailRow(e.key, _travelText(e.value)),
                ],
              ],
              if (detailLines.isNotEmpty) ...[
                _entrySection('STATEMENT DETAIL'),
                for (final s in detailLines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(s,
                        style: AppType.bodySmall()
                            .copyWith(color: cc.textPrimary)),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        // ONE Wrap, not the OverflowBar's stack: on a phone five stacked
        // buttons left the entry 232 px of height (360×740). The Wrap is
        // held to the document's width, as the content is.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: dialogWidth(context, 720)),
          child: Wrap(
            key: const ValueKey('statement-entry-actions'),
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
              // The customer's paper behind a vendor's bill stays in reach,
              // by its own name: it carries what we sell at.
              if (document != null && vendorsPaper)
                TextButton.icon(
                  key: const ValueKey('statement-entry-invoice'),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('Open the invoice'),
                  onPressed: () => runPdfGuarded(
                      () => previewInvoicePdf(document,
                          bankDetails: bank, docSettings: settings),
                      label: 'PDF for ${document.number}'),
                ),
              if (document != null && !vendorsPaper) ...[
                OutlinedButton.icon(
                  key: const ValueKey('statement-entry-preview'),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('View PDF'),
                  onPressed: () => runPdfGuarded(
                      () => previewInvoicePdf(paper!,
                          bankDetails: bank, docSettings: settings),
                      label: 'PDF for ${document.number}'),
                ),
                FilledButton.icon(
                  key: const ValueKey('statement-entry-download'),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: Text(document.kind == 'receipt'
                      ? 'Download receipt'
                      : 'Download invoice'),
                  onPressed: () => runPdfGuarded(
                      () => printInvoicePdf(paper!,
                          bankDetails: bank, docSettings: settings),
                      label: 'PDF for ${document.number}'),
                ),
              ] else
                FilledButton.icon(
                  key: const ValueKey('statement-entry-download'),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Download voucher'),
                  onPressed: () => runPdfGuarded(
                      () => printVoucherPdf(
                          txn: txn,
                          debitAccount: accounts[txn.debitAccountId] ??
                              txn.debitAccountId,
                          creditAccount: accounts[txn.creditAccountId] ??
                              txn.creditAccountId,
                          partyName: party.name,
                          details: detailLines,
                          // Release 3 (P13; SCR-1): every line of an entry
                          // of several lines, debit and credit.
                          lines: entry.lines.length > 1
                              ? voucherPdfLines(entry,
                                  accountName: (id) => accounts[id] ?? id)
                              : null),
                      label: 'voucher PDF'),
                ),
              // Owner, 22 Dec: from a vendor ledger the costing must open
              // in the same current layout as everywhere else, not only
              // through the invoice editor's plain rows. Not on a voided
              // line: its cost is no longer on the invoice.
              if (document != null &&
                  document.kind != 'receipt' &&
                  !txn.voided &&
                  canAllocateCosts(me))
                FilledButton.icon(
                  key: const ValueKey('statement-entry-costs'),
                  icon: const Icon(Icons.price_change_outlined, size: 16),
                  label: const Text('Costs and vendors'),
                  onPressed: () => showInvoiceCosts(context, document),
                ),
              // Edit follows the entry's route (Release 3, R-6): the
              // invoice editor for a sale, tax or advance line and for a
              // vendor's cost bill (decision 5), the receipt editor for a
              // receipt, the narration alone under the "Edit the whole
              // voucher" box for a line of several, today's editor for one
              // hand-posted line, whose new amount voids it and posts a
              // linked corrected copy (D8). A voided line has no Edit.
              if (canEdit && !txn.voided && route.kind != EditRouteKind.none)
                OutlinedButton.icon(
                  key: const ValueKey('statement-entry-edit'),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(route.label),
                  onPressed: () async {
                    final changed = await editEntry(
                      context,
                      ref,
                      current,
                      ledger: allTxns,
                      invoices: docs,
                      onEditInvoice: (invoice) {
                        // As before: the window goes, the editor opens.
                        final container = ProviderScope.containerOf(context);
                        Navigator.pop(context);
                        showInvoiceEditor(context, container,
                            existing: invoice, partyType: invoice.partyType);
                      },
                      onEditReceipt: (receipt) =>
                          showReceiptEditor(context, ref, receipt),
                      onCostDesk: document == null
                          ? null
                          : (e, _) =>
                              showInvoiceCosts(context, e.invoice ?? document),
                      from: from,
                    );
                    // A save on the line itself landed (its narration or
                    // date, or a correction that voided it): this window
                    // shows the entry as it was opened, so it closes, as
                    // it does after Void.
                    if (changed &&
                        context.mounted &&
                        (route.kind == EditRouteKind.oneLine ||
                            route.kind == EditRouteKind.narrationOnly)) {
                      Navigator.pop(context);
                    }
                  },
                ),
              // Void takes every line of the entry together, or refuses
              // with the reason (Release 3, R-3): a journal's legs, a
              // sale's tax line, a receipt with its invoice's Paid lowered
              // in the same write (L-1). A vendor cost bill goes to its own
              // whole-entry desk, as the Register sends it.
              if (canEdit && !txn.voided)
                TextButton.icon(
                  key: const ValueKey('statement-entry-void'),
                  icon: Icon(Icons.block_outlined, size: 16, color: cc.error),
                  label: Text('Void entry',
                      style: TextStyle(color: cc.error)),
                  onPressed: () async {
                    final done = costBillRef(current) != null
                        ? await setCostEntryVoided(context, ref, current, true)
                        : await voidEntry(context, ref, current,
                            ledger: allTxns, invoices: docs, from: from);
                    // This window shows the entry as it was opened: once
                    // the void has landed it closes, as it always did.
                    if (done && context.mounted) Navigator.pop(context);
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The name of the Chart of Accounts sub-head [p] is filed under.
String subHeadNameOf(WidgetRef ref, Party p) {
  final id = subHeadIdOf(p);
  for (final a in ref.read(finAccountsProvider).value ?? const <FinAccount>[]) {
    if (a.id == id) return a.name;
  }
  return '';
}


/// The narration a statement / ledger line carries. A vendor cost
/// bill shows ONLY its clean costing narration — vendor bill number,
/// linked invoice, service with passengers, per-pax Riyal + PKR —
/// never the raw posted description ("Cost of invoice … Line 4: …")
/// doubled with it (owner, 22 Dec). Every other entry keeps its
/// written narration; a sale adds its services. [costs] are the costs of
/// all invoices ([costLinesProvider]).
List<String> statementEntryDetails(
  FinTxn t,
  Iterable<InvoiceDoc> invoices, {
  required String fallback,
  List<String> saleDetails = const [],
  Map<String, List<InvoiceCostLine>> costs = const {},
}) {
  final cost = costStatementDetails(t, invoices, costs);
  if (cost.isNotEmpty) return cost;
  return [
    t.narration.isEmpty ? fallback : t.narration,
    ...saleDetails,
  ];
}

/// Passenger names on the service line(s) a vendor bill pays for, by [costs]
/// as in [statementEntryDetails].
String costPassengerNames(FinTxn t, Iterable<InvoiceDoc> invoices,
    [Map<String, List<InvoiceCostLine>> costs = const {}]) {
  final invoice = linkedInvoiceOf(t, invoices);
  if (invoice == null) return '';
  final names = <String>[];
  for (final i
      in costLinesOf(t, invoice, costs[invoice.number] ?? const [])) {
    for (final n in passengerNamesOnLine(invoice.items[i])) {
      if (!names.contains(n)) names.add(n);
    }
  }
  return names.join(', ');
}

/// The invoice a ledger entry belongs to: its own number for a sale,
/// the invoice it settles for a receipt.
String statementInvoiceNo(FinTxn t, Map<String, InvoiceDoc> invoiceByNumber) {
  // Money on account is on no invoice, whatever its number looks like.
  if (t.moneyOnAccount) return '';
  if (invoiceByNumber.containsKey(t.refNo)) return t.refNo;
  final costAt = t.refNo.indexOf('-COST-');
  if (costAt > 0 && invoiceByNumber.containsKey(t.refNo.substring(0, costAt))) {
    return t.refNo.substring(0, costAt);
  }
  final viaId = t.invoiceId ?? '';
  for (final d in invoiceByNumber.values) {
    if (viaId.isNotEmpty && d.id == viaId) return d.number;
  }
  final settled = invoiceNumberFromReceipt(t.refNo);
  if (invoiceByNumber.containsKey(settled)) return settled;
  return RegExp(r'MF-INV-[A-Z0-9-]+').firstMatch(t.description)?[0] ?? '';
}

/// What stands under "Invoice no.": the invoice's number, or that the money
/// is on none. An entry that never had one shows its own number there.
String statementInvoiceText(
        FinTxn t, Map<String, InvoiceDoc> invoiceByNumber) =>
    t.moneyOnAccount ? 'On account' : statementInvoiceNo(t, invoiceByNumber);

/// The travellers of an invoice in a few words: the first two names,
/// then how many more.
String statementPassengers(InvoiceDoc? d) {
  if (d == null) return '';
  final names = <String>[];
  for (final i in d.items) {
    for (final x in i.details) {
      final l = x.label.toLowerCase();
      if ((l.contains('traveller') ||
              l.contains('passenger') ||
              l.contains('pilgrim') ||
              l == 'name' ||
              l.contains('guest')) &&
          x.value.trim().isNotEmpty &&
          !names.contains(x.value.trim())) {
        names.add(x.value.trim());
      }
    }
  }
  if (names.isEmpty) {
    return d.items.length == 1
        ? d.items.first.heading
        : '${d.items.length} services';
  }
  return names.length <= 2
      ? names.join(', ')
      : '${names.take(2).join(', ')} +${names.length - 2} more';
}

/// A payment's reference: the combined receipt it is a share of, the
/// bank reference written with it, else its own receipt number. Money on
/// account always says its number here: under "Invoice no." it says that it
/// is on none.
String statementPayRef(FinTxn t) {
  final group = RegExp(r'Receipt (MF-CRV-[0-9-]+)').firstMatch(t.description);
  final bank = RegExp(r'Ref: ([^·]+)').firstMatch(t.description);
  final said = [
    if (group != null) group[1]!,
    if (bank != null) bank[1]!.trim(),
  ];
  return [
    if (said.isEmpty || t.moneyOnAccount && said.first != t.refNo) t.refNo,
    ...said,
  ].join(' · ');
}
