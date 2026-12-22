/// A vendor cost is seldom one entry in the ledger. The bill
/// (`<invoice>-COST-1`), the entry that takes it back (`…-COST-1-REV`) and
/// the bill that takes its place (`…-COST-2`) come to what the vendor is
/// owed only together. Approved, voided or brought back one by one they
/// left a vendor at 490,000 for a cost of 250,000, or at minus 240,000.
///
/// This file says which entries belong together, and what approving,
/// voiding and un-voiding one of them has to do to the others. It writes
/// nothing: the costs window's writer (invoice_costs_dialog.dart) and the
/// Vouchers register (cost_register.dart) do.
library;

import 'invoice_costs.dart';
import 'models/finance_models.dart';

/// The reference of the bill that [t] is or takes back; null for an entry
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

/// One cost: its bill, and the entry that took it back. Either may be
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

bool _belong(FinTxn a, FinTxn b) {
  if (a.replacesRef == b.refNo || b.replacesRef == a.refNo) return true;
  final lines = costLineIndexesOf(a.description);
  return costServiceOf(a) == costServiceOf(b) &&
      costLineIndexesOf(b.description).any(lines.contains);
}

/// The costs that were taken back by an entry which still waits, or while
/// they waited themselves, and that belong with [entry], a cost or a
/// reversal an approver is about to post. They are settled with it: the
/// window counts them out, and the vendor was still owed them.
List<CostEntries> settledWith(FinTxn entry, List<FinTxn> txns) => [
      for (final c in costsWith(
          costBillRef(entry)!, entry is CostReversal ? txns : [...txns, entry]))
        if (c.takenBack && c.waiting.isNotEmpty) c,
    ];

/// One entry of the ledger and what becomes of it; null is left as it is.
typedef CostChange = ({FinTxn entry, bool? approved, bool? voided});

/// What one press in the Vouchers register does to the entries of a cost.
class CostStep {
  const CostStep(this.changes, {this.costs = const []}) : refused = '';
  const CostStep.refused(this.refused)
      : changes = const [],
        costs = const [];

  final List<CostChange> changes;

  /// The costs that belong together here, the one that was pressed first.
  final List<CostEntries> costs;

  /// Why nothing can be done, or ''.
  final String refused;

  /// By how much the step moves what the vendor is owed.
  num get moves => changes.fold(0, (sum, c) {
        final t = c.entry;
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
/// never counts beside the one whose place it took, and an entry that takes
/// a bill back never without that bill.
CostStep approvalOf(FinTxn t, List<FinTxn> txns) {
  final ref = costBillRef(t)!;
  final costs = costsWith(ref, txns);
  final own = _ownOf(costs, t);
  if (own == null) return _noBill(t, ref, 'approved');
  if (t.refNo != ref && own.bill.voided) {
    return CostStep.refused('$ref was voided, so there is nothing left for '
        '${t.refNo} to take back, and it was not approved. Void it as well.');
  }
  final takenBack = {
    for (final c in costs)
      if (c.takenBack) c.bill.refNo,
  };
  final changes = [
    for (final c in costs)
      if (c == own || c.takenBack || takenBack.contains(c.bill.replacesRef))
        for (final x in c.waiting) (entry: x, approved: true, voided: null),
  ];
  return changes.any((c) => c.entry.id == t.id)
      ? CostStep(changes, costs: costs)
      : CostStep.refused('${t.refNo} does not wait for approval any more. '
          'Nothing was changed.');
}

/// Voiding [t]. A bill that was taken back goes together with the entry
/// that took it back.
CostStep voidingOf(FinTxn t, List<FinTxn> txns) {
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

/// Bringing [t] back. An entry that takes a bill back comes with that bill
/// when both are voided; a bill that was taken back comes with the entry
/// that did it, unless [alone]: then it is owed again.
CostStep unvoidingOf(FinTxn t, List<FinTxn> txns, {bool alone = false}) {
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
  // An entry that counts never takes back a bill that waits.
  final counts = back != null &&
      back.approved &&
      (!back.voided || coming.contains(back));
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

CostStep _noBill(FinTxn t, String ref, String done) =>
    CostStep.refused('$ref, the bill that ${t.refNo} takes back, is not in '
        'the ledger. ${t.refNo} was not $done.');
