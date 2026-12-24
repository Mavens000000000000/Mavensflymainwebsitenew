/// A vendor cost is seldom one entry in the ledger. The bill
/// (`<invoice>-COST-1`), the entry that cancels it (`…-COST-1-REV`) and
/// the bill that takes its place (`…-COST-2`) come to what the vendor is
/// owed only together. Approved, voided or brought back one by one they
/// left a vendor at 490,000 for a cost of 250,000, or at minus 240,000.
///
/// This file says which entries belong together, and what approving,
/// voiding and un-voiding one of them has to do to the others. It writes
/// nothing: the costs window's writer (invoice_costs_dialog.dart) and the
/// Vouchers register (cost_register.dart) do.
library;

import '../core/utils/format.dart' show money2, moneyPkr;
import 'cost_places.dart';
import 'invoice_costs.dart';
import 'models/cms_models.dart' show InvoiceDoc;
import 'models/finance_models.dart';

/// The reference of the bill that [t] is or cancels; null for an entry
/// that is no vendor cost of an invoice.
String? costBillRef(FinTxn t) {
  if (t.refNo.lastIndexOf('-COST-') <= 0) return null;
  final takesBack = t.refNo.endsWith('-REV');
  return switch (t.voucher) {
    VoucherType.bill when !takesBack => t.refNo,
    VoucherType.journal when takesBack =>
      t.refNo.substring(0, t.refNo.length - '-REV'.length),
    _ => null,
  };
}

/// Where the references of the costs of [billRef]'s invoice begin.
String costPrefixOf(String billRef) =>
    billRef.substring(0, billRef.lastIndexOf('-COST-') + '-COST-'.length);

/// The department the invoice has now, as far as its cost entries tell it.
/// Every bill carries the department the invoice had when it was written
/// (the ledger takes no other), so where the bills of one invoice disagree
/// the newest one carries the current department. Null when they agree:
/// then nothing in the entries says whether the invoice has moved since.
/// For a desk whose account may not read the invoice itself.
String? deptOfNewestBill(Iterable<FinTxn> txns) {
  FinTxn? newest;
  final depts = <String?>{};
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || costBillRef(t) == null) continue;
    depts.add(t.dept);
    if (newest == null || _costNumber(t) > _costNumber(newest)) newest = t;
  }
  return depts.length > 1 ? newest!.dept : null;
}

/// The n of `<invoice>-COST-<n>`; bills are numbered as they are written.
int _costNumber(FinTxn t) =>
    int.tryParse(t.refNo.substring(t.refNo.lastIndexOf('-') + 1)) ?? 0;

/// One cost: its bill, and the entry that cancelled it. Either may be
/// voided.
class CostEntries {
  const CostEntries(this.bill, [this.back]);
  final FinTxn bill;
  final FinTxn? back;

  bool get takenBack => !bill.voided && back != null && !back!.voided;

  /// The bill is owed, or will be once it is approved.
  bool get stands => !bill.voided && !takenBack;

  /// What counts nowhere yet because no approver has seen it.
  List<FinTxn> get waiting => [
        for (final x in [bill, ?back])
          if (!x.voided && !x.approved) x,
      ];
}

/// The cost [billRef] and the others of its invoice that belong with it:
/// the one whose place it took, the one that took its place, and whatever
/// else was entered for the same service on the same line, which takes one
/// cost at a time.
List<CostEntries> costsWith(String billRef, Iterable<FinTxn> txns) {
  final prefix = costPrefixOf(billRef);
  final bills = <FinTxn>[];
  final backs = <String, FinTxn>{};
  for (final t in txns) {
    final ref = costBillRef(t);
    if (ref == null || !ref.startsWith(prefix)) continue;
    if (t.voucher == VoucherType.bill) {
      bills.add(t);
    } else if (backs[ref]?.voided ?? true) {
      backs[ref] = t;
    }
  }
  final found = [
    for (final b in bills)
      if (b.refNo == billRef) b,
  ];
  // Every one found may lead to another.
  for (var i = 0; i < found.length; i++) {
    for (final b in bills) {
      if (!found.contains(b) && _belong(found[i], b)) found.add(b);
    }
  }
  return [for (final b in found) CostEntries(b, backs[b.refNo])];
}

bool _belong(FinTxn a, FinTxn b) =>
    a.replacesRef == b.refNo ||
    b.replacesRef == a.refNo ||
    _sameLine(a, b) ||
    _onNoLine(a, b);

bool _sameLine(FinTxn a, FinTxn b) {
  final lines = costLineIndexesOf(a.description);
  return costServiceOf(a) == costServiceOf(b) &&
      costLineIndexesOf(b.description).any(lines.contains);
}

/// True when [a] and [b] would be owed twice for the same thing: both for
/// one service on one line, or one in the place of the other.
bool sameCostPlace(FinTxn a, FinTxn b) =>
    a.replacesRef == b.refNo || b.replacesRef == a.refNo || _sameLine(a, b);

/// Two costs of one service that name no line.
bool _onNoLine(FinTxn a, FinTxn b) =>
    costServiceOf(a) == costServiceOf(b) &&
    costLineIndexesOf(a.description).isEmpty &&
    costLineIndexesOf(b.description).isEmpty;

/// True when [next] says that it corrects [gone] (replacesRef).
bool _saysItCorrects(CostEntries next, CostEntries gone) =>
    next.bill.replacesRef == gone.bill.refNo;

/// How long after the entry that cancelled [gone] a bill that says nothing
/// was written by the same person for the same place, in milliseconds;
/// null when it was not, or not within two seconds. Corrections from
/// before this change said nothing: their bill was written in one go with
/// the cancellation, and so is the nearest in time. A bill written since
/// says what it replaces, '' when nothing (storedWithoutReplacesRef), so
/// the moment it was written is never asked of it: two desks' clocks may
/// differ, and a cost entered two seconds after another's removal is not
/// a correction of it.
int? _writtenWith(CostEntries next, CostEntries gone) {
  if (next.bill.replacesRef.isNotEmpty || !next.bill.storedWithoutReplacesRef) {
    return null;
  }
  final at = next.bill.createdAt, out = gone.back?.createdAt;
  if (at == null || out == null || at.isBefore(out)) return null;
  final gap = at.difference(out).inMilliseconds;
  return gap < 2000 &&
          next.bill.createdBy == gone.back!.createdBy &&
          (_sameLine(next.bill, gone.bill) || _onNoLine(next.bill, gone.bill))
      ? gap
      : null;
}

/// The bill written in one go with the entry that cancelled [gone], the
/// nearest in time where the clock of a desk puts two there; null when
/// none was.
CostEntries? _nearestWith(CostEntries gone, Iterable<CostEntries> costs) {
  CostEntries? nearest;
  int? nearestGap;
  for (final c in costs) {
    if (identical(c, gone) || c.bill.voided) continue;
    final gap = _writtenWith(c, gone);
    if (gap != null && (nearestGap == null || gap < nearestGap)) {
      nearest = c;
      nearestGap = gap;
    }
  }
  return nearest;
}

/// True when [next] corrects [gone]: it says so (replacesRef), or it says
/// nothing and was written in one go with the entry that cancelled [gone].
/// The two are one cost either way round: what is done to the one is done
/// to the other.
bool _corrects(
        CostEntries next, CostEntries gone, Iterable<CostEntries> costs) =>
    next.bill.replacesRef.isNotEmpty
        ? _saysItCorrects(next, gone)
        : identical(_nearestWith(gone, costs), next);

/// The cost that took the place of [gone]: the one that corrects it; else,
/// once [gone] was cancelled, the first one entered after that for the same
/// service on the same line. A cost that already stood beside [gone] is
/// another cost: what becomes of the one is never done to the other.
///
/// [posting] is the bill about to be written, if any: it has no time yet
/// and comes after all the others. A stored bill without a time is old and
/// is never taken for the one that came after.
CostEntries? _placeTakenBy(CostEntries gone, List<CostEntries> costs,
    [FinTxn? posting]) {
  final others = [
    for (final c in costs)
      if (!identical(c, gone) && !c.bill.voided) c
  ];
  for (final c in others) {
    if (_saysItCorrects(c, gone)) return c;
  }
  final nearest = _nearestWith(gone, others);
  if (nearest != null) return nearest;
  final back = gone.back;
  if (back == null || back.voided) return null;
  final out = back.createdAt;
  // To the microsecond: a bill written in the same millisecond as the
  // cancellation, but before it, was not entered after it.
  int after(FinTxn b) => identical(b, posting)
      ? 9000000000000000
      : b.createdAt == null || out == null
          ? -1
          : b.createdAt!.difference(out).inMicroseconds;
  final next = [
    for (final c in others)
      if (c.bill.replacesRef.isEmpty &&
          after(c.bill) >= 0 &&
          _sameLine(c.bill, gone.bill))
        c
  ]..sort((a, b) => after(a.bill).compareTo(after(b.bill)));
  return next.firstOrNull;
}

/// What a person who holds the number [billRef] has to know when that bill was
/// taken back: which bill has its place now, or that none has. '' for one that
/// stands, and for one that [txns] do not have.
///
/// A payment keeps the number of the bill it was made for, and the vendor's
/// statement shows only the bills that stand (owner, 22 Dec).
String takenBackWords(String billRef, Iterable<FinTxn> txns) {
  if (billRef.lastIndexOf('-COST-') <= 0) return '';
  final costs = costsWith(billRef, txns);
  if (costs.isEmpty || !costs.first.takenBack) return '';
  CostEntries? now = costs.first;
  final seen = <CostEntries>{};
  while (now != null && now.takenBack && seen.add(now)) {
    now = _placeTakenBy(now, costs);
  }
  return now == null || now.takenBack
      ? '$billRef was cancelled since.'
      : '$billRef was corrected: now ${now.bill.refNo}.';
}

/// [own] and those of [costs] that are one cost with it: what it took the
/// place of, one after the other, and what corrected it since. A cost that
/// only came to a line after [own] was taken off it is settled with [own]
/// when it is approved, not the other way round: it waits for its own
/// approval. [posting] is the bill about to be written, if any.
List<CostEntries> _oneWith(CostEntries own, List<CostEntries> costs,
    [FinTxn? posting]) {
  final found = [own];
  for (var i = 0; i < found.length; i++) {
    for (final c in costs) {
      if (!found.contains(c) &&
          (_corrects(c, found[i], costs) ||
              identical(_placeTakenBy(c, costs, posting), found[i]))) {
        found.add(c);
      }
    }
  }
  return found;
}

/// The costs that were cancelled by an entry which still waits, or while
/// they waited themselves, and that belong with [entry], a cost or a
/// reversal an approver is about to post. They are settled with it: the
/// window counts them out, and the vendor was still owed them.
List<CostEntries> settledWith(FinTxn entry, List<FinTxn> txns) {
  final posting = entry is CostReversal ? null : entry;
  final costs = costsWith(costBillRef(entry)!, [...txns, ?posting]);
  return [
    if (costs.isNotEmpty)
      for (final c in _oneWith(costs.first, costs, posting))
        if (c.takenBack && c.waiting.isNotEmpty) c
  ];
}

/// The one cost of [service] on line [line] (from 0) of invoice [number]
/// whose removal still waits for an approver, or null: none, or more than
/// one (the Posting Center once numbered two costs of a service by one
/// line; there the clocks of the desks still tell which the new one
/// follows). Of a cost corrected while its removal waited, and whose
/// correction waits to be removed too, it is the last bill: the one no
/// other of them replaces. A new cost entered on the line takes its place
/// and says so, in replacesRef: the two are then settled together whatever
/// the clocks of the desks say. With the [invoice] at hand a cost that names
/// its line otherwise than by its number is found too ([CostPlaces]).
FinTxn? costAwaitingRemovalOn(
    String number, int line, String service, Iterable<FinTxn> txns,
    {InvoiceDoc? invoice}) {
  final places = invoice == null
      ? null
      : CostPlaces(invoice, invoiceCostLines(number, txns));
  List<int> linesOf(FinTxn t) =>
      places?.linesOf(t.refNo) ?? costLineIndexesOf(t.description);
  final backs = <String, FinTxn>{};
  for (final t in txns) {
    if (t.voucher == VoucherType.journal &&
        !t.voided &&
        t.refNo.endsWith('-REV')) {
      backs[t.refNo] = t;
    }
  }
  final gone = [
    for (final t in txns)
      if (t.voucher == VoucherType.bill &&
          !t.voided &&
          t.refNo.startsWith('$number-COST-') &&
          costServiceOf(t) == service &&
          linesOf(t).contains(line) &&
          backs[costReversalRef(t.refNo)]?.approved == false)
        t
  ];
  final last = [
    for (final t in gone)
      if (!gone.any((o) => o.replacesRef == t.refNo)) t
  ];
  return last.length == 1 ? last.single : null;
}

/// Why the ledger takes no change of an entry any more, as its rules say
/// it (firestore.rules: booksOpen, invoiceDeptAgrees).
enum CostLocked {
  /// It is dated in a month that is closed.
  closedMonth('its month is closed', 'Reopen the month'),

  /// It carries the department the invoice had when it was entered, and
  /// the invoice has moved since.
  otherDepartment(
      'the invoice has moved to another department since it was entered',
      'Put the department back');

  const CostLocked(this.because, this.wayOut);

  /// "… cannot be approved now: [because]."
  final String because;

  /// "[wayOut], then approve it."
  final String wayOut;
}

/// Says of an entry why the ledger takes no change of it, or null.
typedef CostLock = CostLocked? Function(FinTxn entry);

/// Why [stuck], which waits for approval, cannot be approved now, and the
/// way out. [cancels] is the bill it cancels while the vendor is still
/// owed it; null for a bill, and for a pair of which both halves wait.
String cannotApproveWords(FinTxn stuck, CostLocked why,
        {FinTxn? cancels, String Function(num) money = moneyPkr}) =>
    '${stuck.refNo} waits for approval and cannot be approved now: '
    '${why.because}.'
    '${cancels == null ? '' : ' It cancels ${cancels.refNo}, '
        '${money(cancels.amountPkr)}, which the vendor is owed until then.'}'
    ' ${why.wayOut}, then approve ${stuck.refNo}. Nothing was changed.';

/// Why the bill of [c] and the entry that cancels it cannot come to count
/// together, or null: the sum or the vendor of the one differs from the
/// other's (the register's one-row editor changes an entry alone), so the
/// two would not cancel out and the vendor would be owed the difference.
String? unequalWords(CostEntries c, {String Function(num) money = moneyPkr}) {
  final back = c.back;
  if (back == null) return null;
  final sum = money2(back.amountPkr) != money2(c.bill.amountPkr);
  final vendor = back.partyId != c.bill.partyId;
  if (!sum && !vendor) return null;
  return '${back.refNo} cancels ${c.bill.refNo} by ${money(back.amountPkr)}, '
      'but ${c.bill.refNo} is ${money(c.bill.amountPkr)}'
      '${vendor ? ', to another vendor,' : ''} now, so the two would not '
      'cancel out. Edit one of them so that they agree, or void both and '
      'enter the cost anew. Nothing was changed.';
}

/// A cost and the entry that cancels it both wait, and [stuck], one of the
/// two, cannot be approved now: as they stand they count nowhere.
String _pairStuckWords(CostEntries c, FinTxn stuck, CostLocked why) =>
    '${c.bill.refNo} and ${c.back!.refNo}, which cancels it, both wait for '
    'approval, and ${stuck.refNo} cannot be approved now: ${why.because}. As '
    'they stand the two count nowhere. ${why.wayOut} to approve them '
    'together, or leave them as they are. Nothing was changed.';

/// [next] would come to count beside [gone], whose place it took.
String _stillCountsWords(CostEntries next, CostEntries gone) {
  final back = gone.back;
  final wayOut = back == null
      ? 'Remove ${gone.bill.refNo} first, or void it.'
      : '${back.refNo}, which cancelled it, was voided. Un-void '
          '${back.refNo} first, or void ${gone.bill.refNo}.';
  return '${next.bill.refNo} takes the place of ${gone.bill.refNo}, which '
      'still counts${back == null ? '.' : ':'} $wayOut Nothing was changed.';
}

/// What an approver's [entry] (a cost or a reversal about to be posted)
/// settles of [txns]: the waiting entries of earlier costs that are
/// approved with it. Or why nothing can be posted: a bill that counts is
/// cancelled by an entry that [locked] says the ledger takes no change of
/// any more. A pair of which both halves wait and cannot be changed counts
/// nowhere and is left as it is. The writer decides the same from the
/// database when it writes; this is for the question before.
({List<FinTxn> approves, String? refused}) settlingOf(
    FinTxn entry, List<FinTxn> txns,
    {CostLock? locked, String Function(num) money = moneyPkr}) {
  final approves = <FinTxn>[];
  for (final c in settledWith(entry, txns)) {
    // Approved along, the two must cancel out.
    final unequal = unequalWords(c, money: money);
    if (unequal != null) return (approves: const [], refused: unequal);
    final stuck = _stuckOf(c, locked);
    if (stuck == null) {
      approves.addAll(c.waiting);
      continue;
    }
    if (!c.bill.approved) continue;
    final (x, why) = stuck;
    return (
      approves: const [],
      refused: cannotApproveWords(x, why, cancels: c.bill, money: money)
    );
  }
  return (approves: approves, refused: null);
}

/// The first waiting entry of [c] that [locked] says cannot be approved,
/// and why; null when all of them can.
(FinTxn, CostLocked)? _stuckOf(CostEntries c, CostLock? locked) {
  for (final x in c.waiting) {
    final why = locked?.call(x);
    if (why != null) return (x, why);
  }
  return null;
}

/// One entry of the ledger and what becomes of it; null is left as it is.
typedef CostChange = ({FinTxn entry, bool? approved, bool? voided});

/// A cost a step leaves as it is: [stuck], which waits, cannot be approved
/// now ([why]), and what waits of the cost counts nowhere until it can.
typedef CostLeft = ({CostEntries cost, FinTxn stuck, CostLocked why});

/// What one press in the Vouchers register does to the entries of a cost.
class CostStep {
  const CostStep(this.changes, {this.costs = const [], this.left = const []})
      : refused = '';
  const CostStep.refused(this.refused)
      : changes = const [],
        costs = const [],
        left = const [];

  final List<CostChange> changes;

  /// The costs that belong together here, the one that was pressed first.
  final List<CostEntries> costs;

  /// The costs that belong here too but are left as they are, so that the
  /// question can name them.
  final List<CostLeft> left;

  /// Why nothing can be done, or ''.
  final String refused;

  /// By how much the step moves what the vendor is owed.
  num get moves => movesOf(null);

  /// The vendors whose balance the step touches.
  Set<String> get parties => {for (final c in changes) ?c.entry.partyId};

  /// By how much it moves what [party] is owed; of all when that is null.
  num movesOf(String? party) => changes.fold(0, (sum, c) {
        final t = c.entry;
        if (party != null && t.partyId != party) return sum;
        final before = t.approved && !t.voided ? 1 : 0;
        final after =
            (c.approved ?? t.approved) && !(c.voided ?? t.voided) ? 1 : 0;
        final owed = t.voucher == VoucherType.bill ? t.amountPkr : -t.amountPkr;
        return sum + owed * (after - before);
      });

  /// True when [other] does the very same to the very same entries.
  bool sameAs(CostStep other) => _told == other._told;

  String get _told => ([
        for (final (:entry, :approved, :voided) in changes)
          '${entry.id} ${entry.amountPkr} ${entry.approved} ${entry.voided} '
              '$approved $voided',
      ]..sort())
          .join('\n');
}

/// Approving [t]: with it goes what belongs to it and waits as well. A cost
/// never counts beside the one whose place it took, and an entry that
/// cancels a bill never without that bill.
///
/// [locked] says of an entry that the ledger takes no change of it any
/// more: its month is closed, or the invoice has moved to another
/// department. What waits of another cost and cannot be changed is left as
/// it is, for it counts nowhere: a bill and the entry that cancels it which
/// both still wait, and a later bill that waits and would only have gone
/// along (its own approval is refused by name until the ledger takes it).
/// Pressed themselves, they are refused with the reason. A bill that counts
/// and cannot be cancelled is refused with the reason and the way out.
CostStep approvalOf(FinTxn t, List<FinTxn> txns,
    {CostLock? locked, String Function(num) money = moneyPkr}) {
  if (!_inLedger(t, txns)) return _goneFromLedger(t);
  final ref = costBillRef(t)!;
  final costs = costsWith(ref, txns);
  final own = _ownOf(costs, t);
  if (own == null) return _noBill(t, ref, 'approved');
  if (t.refNo != ref && own.bill.voided) {
    return CostStep.refused('$ref was voided, so there is nothing left for '
        '${t.refNo} to cancel, and it was not approved. Void it as well.');
  }
  if (_same(t, txns)!.approved) return _waitsNoMore(t);
  final one = _oneWith(own, costs);
  final changes = <CostChange>[];
  final left = <CostLeft>[];
  for (final c in one) {
    // A cost that stood beside the one pressed is another cost.
    final other = c != own &&
        !c.takenBack &&
        !one.any((gone) => gone.takenBack && _corrects(c, gone, costs));
    if (other) continue;
    final stuck = _stuckOf(c, locked);
    if (stuck != null) {
      final (x, why) = stuck;
      // Its bill waits and cannot be changed: nothing of it counts, and the
      // step of another cost leaves it as it is.
      if (c != own && !c.bill.approved) {
        left.add((cost: c, stuck: x, why: why));
        continue;
      }
      return CostStep.refused(c.waiting.length == 2
          ? _pairStuckWords(c, x, why)
          : cannotApproveWords(x, why,
              cancels:
                  x.refNo != c.bill.refNo && c.bill.approved ? c.bill : null,
              money: money));
    }
    for (final x in c.waiting) {
      changes.add((entry: x, approved: true, voided: null));
    }
  }
  // A bill and the entry that cancels it, approved together, must cancel
  // out: one of them may have been edited alone since.
  bool touched(FinTxn x) => changes.any((y) => y.entry.id == x.id);
  for (final c in one) {
    if (c.takenBack &&
        (touched(c.bill) || touched(c.back!)) &&
        (c.bill.approved || touched(c.bill)) &&
        (c.back!.approved || touched(c.back!))) {
      final unequal = unequalWords(c, money: money);
      if (unequal != null) return CostStep.refused(unequal);
    }
  }
  // A bill never comes to count beside the one whose place it took.
  for (final x in changes) {
    if (x.entry.voucher != VoucherType.bill) continue;
    final c = one.firstWhere((c) => c.bill.id == x.entry.id);
    for (final gone in one) {
      if (gone == c || !_corrects(c, gone, costs)) continue;
      if (gone.bill.approved && gone.stands) {
        return CostStep.refused(_stillCountsWords(c, gone));
      }
    }
  }
  return changes.any((c) => c.entry.id == t.id)
      ? CostStep(changes, costs: costs, left: left)
      : _waitsNoMore(t);
}

/// Voiding [t]. A bill that was cancelled goes together with the entry
/// that cancelled it.
CostStep voidingOf(FinTxn t, List<FinTxn> txns) {
  if (!_inLedger(t, txns)) return _goneFromLedger(t);
  final ref = costBillRef(t)!;
  final costs = costsWith(ref, txns);
  final own = _ownOf(costs, t);
  final going = [
    if (t.refNo == ref) ...[?own?.bill, ?own?.back] else ?_same(t, txns),
  ].where((x) => !x.voided).toList();
  return going.any((x) => x.id == t.id)
      ? CostStep([
          for (final x in going) (entry: x, approved: null, voided: true),
        ], costs: costs)
      : CostStep.refused('${t.refNo} is voided already. Nothing was changed.');
}

/// Bringing [t] back. An entry that cancels a bill comes with that bill
/// when both are voided; a bill that was cancelled comes with the entry
/// that did it, unless [alone]: then it is owed again.
CostStep unvoidingOf(FinTxn t, List<FinTxn> txns,
    {bool alone = false, String Function(num) money = moneyPkr}) {
  if (!_inLedger(t, txns)) return _goneFromLedger(t);
  final ref = costBillRef(t)!;
  final costs = costsWith(ref, txns);
  final own = _ownOf(costs, t);
  if (own == null) return _noBill(t, ref, 'brought back');
  final CostEntries(:bill, :back) = own;
  final coming = [
    if (t.refNo == ref) ...[bill, if (!alone) ?back] else ...[?back, bill],
  ].where((x) => x.voided).toList();
  if (!coming.any((x) => x.id == t.id)) {
    return CostStep.refused('${t.refNo} is not voided any more. Nothing was '
        'changed.');
  }
  // An entry that counts never cancels a bill that waits.
  final counts = back != null &&
      back.approved &&
      (!back.voided || coming.contains(back));
  // Brought back to count against each other, the two must cancel out.
  final billCounts = (bill.approved || counts) &&
      (!bill.voided || coming.contains(bill));
  if (counts && billCounts) {
    final unequal = unequalWords(own, money: money);
    if (unequal != null) return CostStep.refused(unequal);
  }
  return CostStep([
    for (final x in {...coming, if (counts && !bill.approved) bill})
      (
        entry: x,
        approved: x == bill && counts && !bill.approved ? true : null,
        voided: x.voided ? false : null,
      ),
  ], costs: costs);
}

/// The cost [t] belongs to itself, among [costs], which begin with it.
CostEntries? _ownOf(List<CostEntries> costs, FinTxn t) =>
    costs.where((c) => c.bill.id == t.id).firstOrNull ?? costs.firstOrNull;

FinTxn? _same(FinTxn t, List<FinTxn> txns) =>
    txns.where((x) => x.id == t.id).firstOrNull;

bool _inLedger(FinTxn t, List<FinTxn> txns) => _same(t, txns) != null;

/// Only the Super Admin deletes an entry; the question was open meanwhile.
CostStep _goneFromLedger(FinTxn t) => CostStep.refused(
    '${t.refNo} is not in the ledger any more. Nothing was changed.');

CostStep _waitsNoMore(FinTxn t) => CostStep.refused(
    '${t.refNo} does not wait for approval any more. Nothing was changed.');

CostStep _noBill(FinTxn t, String ref, String done) =>
    CostStep.refused('$ref, the bill that ${t.refNo} cancels, is not in '
        'the ledger. ${t.refNo} was not $done.');
