/// Approve, void and un-void for a vendor cost in the Vouchers register.
/// A cost is several entries that only add up together (cost_steps.dart),
/// and another desk may change one of them while the question is on the
/// screen. So the question says all that will happen, and then exactly
/// that is written, or nothing.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../data/cost_steps.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart' show costDocId, costReversalRef;
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

/// Works the step out from the entries: once for the question, and once
/// more from the database when it is written.
typedef _Rule = CostStep Function(List<FinTxn> txns);

/// Approves [t] with all that waits and belongs to it.
Future<void> approveCostEntry(
    BuildContext context, WidgetRef ref, FinTxn t) async {
  final seen = await _entriesOf(context, ref, t);
  if (seen == null || !context.mounted) return;
  CostStep rule(List<FinTxn> txns) => approvalOf(t, txns);
  final step = rule(seen);
  if (step.refused.isNotEmpty) {
    return _say(ScaffoldMessenger.of(context), step.refused, error: true);
  }
  final n = step.changes.length;
  final names = _namesOf(step);
  final sure = await confirmDialog(context,
      title: switch (n) {
        1 => 'Approve voucher $names?',
        2 => 'Approve $names?',
        _ => 'Approve these $n entries?',
      },
      message: n == 1
          ? '${t.voucher.label} of ${rs(t.amountPkr)} will count in balances '
              'and reports. ${_effectOf(step)}'
          : '${_storyOf(step)} $names belong together and are approved '
              'together. ${_effectOf(step)}',
      confirmLabel: switch (n) {
        1 => 'Approve',
        2 => 'Approve both',
        _ => 'Approve all $n',
      },
      destructive: false);
  if (!sure || !context.mounted) return;
  await _write(context, ref, seen, step, rule, 'approved');
}

/// Voids [t], or brings it back, with what belongs to it. True when it was
/// written.
Future<bool> setCostEntryVoided(
        BuildContext context, WidgetRef ref, FinTxn t, bool voided) =>
    voided ? _void(context, ref, t) : _unvoid(context, ref, t);

Future<bool> _void(BuildContext context, WidgetRef ref, FinTxn t) async {
  final seen = await _entriesOf(context, ref, t);
  if (seen == null || !context.mounted) return false;
  CostStep rule(List<FinTxn> txns) => voidingOf(t, txns);
  final step = rule(seen);
  if (step.refused.isNotEmpty) {
    _say(ScaffoldMessenger.of(context), step.refused, error: true);
    return false;
  }
  final bill = costBillRef(t)!;
  final both = step.changes.length > 1;
  final effect = _effectOf(step);
  final sure = await confirmDialog(context,
      title: 'Void ${t.refNo}?',
      message: t.refNo != bill
          ? '${t.refNo} takes $bill, ${rs(t.amountPkr)}, back. Without it '
              'that cost stands again. $effect${_besides(step, bill)}'
          : both
              ? '${_storyOf(step)} The two are voided together. $effect Both '
                  'stay visible for the audit trail.'
              : '${rs(t.amountPkr)} will be excluded from every balance, '
                  'statement and report, but stays visible for the audit '
                  'trail. Entries are voided, never deleted. $effect',
      confirmLabel: both ? 'Void both' : 'Void entry');
  if (!sure || !context.mounted) return false;
  return _write(context, ref, seen, step, rule, 'voided');
}

Future<bool> _unvoid(BuildContext context, WidgetRef ref, FinTxn t) async {
  final seen = await _entriesOf(context, ref, t);
  if (seen == null || !context.mounted) return false;
  final bill = costBillRef(t)!;
  final step = unvoidingOf(t, seen);
  if (step.refused.isNotEmpty) {
    _say(ScaffoldMessenger.of(context), step.refused, error: true);
    return false;
  }
  final alone = unvoidingOf(t, seen, alone: true);
  bool? just = false;
  if (t.refNo == bill && !alone.sameAs(step)) {
    just = await _twoWays(context, t, step, alone);
  } else {
    final both = step.changes.where((c) => c.voided == false).length > 1;
    final sure = await confirmDialog(context,
        title: 'Un-void ${t.refNo}?',
        message: both
            ? '${t.refNo} takes $bill, ${rs(t.amountPkr)}, back, and both are '
                'voided. They come back together, for one without the other '
                'would be wrong. ${_effectOf(step)}'
            : t.refNo == bill
                ? '${t.refNo}, ${rs(t.amountPkr)}, comes back exactly as it '
                    'was posted. ${_effectOf(step)}${_besides(step, bill)}'
                : '${t.refNo} takes $bill, ${rs(t.amountPkr)}, out again. '
                    '${_effectOf(step)}',
        confirmLabel: both ? 'Bring back both' : 'Un-void entry',
        destructive: false);
    if (!sure) return false;
  }
  if (just == null || !context.mounted) return false;
  final only = just;
  return _write(context, ref, seen, only ? alone : step,
      (txns) => unvoidingOf(t, txns, alone: only), 'un-voided');
}

/// A cost that was taken back and then voided with the entry that did it
/// can come back in two ways: true for the cost alone, null for neither.
Future<bool?> _twoWays(BuildContext context, FinTxn t, CostStep both,
        CostStep alone) =>
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Un-void ${t.refNo}?'),
        content: SingleChildScrollView(
          child: Text(
              '${t.refNo}, ${rs(t.amountPkr)}, was taken back by '
              '${costReversalRef(t.refNo)}, and both are voided.\n\n'
              'Bring back both: the cost stays taken back. '
              '${_effectOf(both)}\n\n'
              'Only the cost: it stands again. ${_effectOf(alone)}'
              '${_besides(alone, t.refNo)}',
              style: AppType.body()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          TextButton(
              key: const ValueKey('unvoid-cost-alone'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Only the cost')),
          FilledButton(
              key: const ValueKey('unvoid-cost-both'),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Bring back both')),
        ],
      ),
    );

/// [t] and every entry that belongs with it, from the list when a screen
/// is watching it, else asked of the database. Null, with the reason on
/// the screen, when that could not be read.
Future<List<FinTxn>?> _entriesOf(
    BuildContext context, WidgetRef ref, FinTxn t) async {
  final messenger = ScaffoldMessenger.of(context);
  final bill = costBillRef(t)!;
  var txns = ref.read(finTxnsProvider).value;
  if (txns == null) {
    final from = costPrefixOf(bill);
    try {
      final got = await FirebaseFirestore.instance
          .collection('finTxns')
          .where('refNo', isGreaterThanOrEqualTo: from)
          .where('refNo', isLessThan: '$from\uf8ff')
          .get();
      txns = [for (final d in got.docs) FinTxn.fromMap(d.id, d.data())];
    } catch (_) {
      _say(
          messenger,
          'Could not read the entries that belong to ${t.refNo}. A cost and '
          'the entry that takes it back go together. Nothing was changed. Try '
          'again in a moment.',
          error: true);
      return null;
    }
  }
  final found = [
    for (final c in costsWith(bill, txns)) ...[c.bill, ?c.back],
  ];
  return [
    ...found,
    if (!found.any((x) => x.id == t.id))
      txns.where((x) => x.id == t.id).firstOrNull ?? t,
  ];
}

/// Writes [asked] to the ledger and says so. The entries are read again in
/// the same go, and where they no longer stand as they did for the
/// question, nothing is written. True when it was.
Future<bool> _write(BuildContext context, WidgetRef ref, List<FinTxn> seen,
    CostStep asked, _Rule rule, String done) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(adminRepoProvider);
  final said = '${asked.changes.length == 1 ? 'Voucher' : 'Vouchers'} '
      '${_namesOf(asked)} $done';
  var refused = '';
  final answered = await runGuarded(context,
      () async => refused = await commitCostStep(seen, asked, rule),
      denied: 'The ledger did not take this. Your account may not have the '
          'right to it, or the month of one of these entries is closed. '
          'Nothing was changed.',
      messenger: messenger);
  if (!answered) return false;
  if (refused.isNotEmpty) {
    _say(messenger, refused, error: true);
    return false;
  }
  _say(messenger, '$said.');
  try {
    await repo.logChange(action: 'save', summary: said);
  } catch (_) {
    // The change is in the ledger; the note is best effort.
  }
  return true;
}

/// '' when [asked] was written, else why not. The reason is handed back,
/// not thrown: on the web an error loses its words inside a transaction.
@visibleForTesting
Future<String> commitCostStep(List<FinTxn> seen, CostStep asked,
    CostStep Function(List<FinTxn> txns) rule) {
  final db = FirebaseFirestore.instance;
  final txns = db.collection('finTxns');
  final ids = {
    for (final x in seen) x.id,
    // An entry that takes a bill back may have come in since.
    for (final x in seen)
      if (x.voucher == VoucherType.bill &&
          !seen.any((y) => y.refNo == costReversalRef(x.refNo)))
        costDocId(costReversalRef(x.refNo)),
  };
  return db.runTransaction((tx) async {
    final now = <FinTxn>[];
    for (final id in ids) {
      final d = await tx.get(txns.doc(id));
      if (d.data() case final data?) now.add(FinTxn.fromMap(id, data));
    }
    final step = rule(now);
    if (step.refused.isNotEmpty) return step.refused;
    if (!step.sameAs(asked)) {
      return '${_namesOf(asked)} changed on another desk while the question '
          'was open. Nothing was changed. Look at the cost again.';
    }
    for (final (:entry, :approved, :voided) in step.changes) {
      tx.update(txns.doc(entry.id),
          {'approved': ?approved, 'voided': ?voided});
    }
    return '';
  });
}

void _say(ScaffoldMessengerState messenger, String words,
        {bool error = false}) =>
    messenger.showSnackBar(SnackBar(
        backgroundColor: error ? cc.error : null, content: Text(words)));

/// "X-COST-1 and X-COST-1-REV": the entries of [step].
String _namesOf(CostStep step) {
  final names = [for (final c in step.changes) c.entry.refNo];
  return names.length < 2
      ? names.join()
      : '${names.take(names.length - 1).join(', ')} and ${names.last}';
}

String _effectOf(CostStep step) => switch (step.moves) {
      0 => "The vendor's balance does not change.",
      > 0 => 'The vendor is owed ${rs(step.moves)} more.',
      _ => 'The vendor is owed ${rs(-step.moves)} less.',
    };

/// What became of each cost that [step] touches, oldest first.
String _storyOf(CostStep step) {
  final touched = {for (final c in step.changes) c.entry.id};
  final costs = [
    for (final c in step.costs)
      if (touched.contains(c.bill.id) || touched.contains(c.back?.id)) c,
  ]..sort((a, b) => a.bill.date.compareTo(b.bill.date));
  return [
    for (final c in costs)
      '${c.bill.refNo}, ${rs(c.bill.amountPkr)}, '
          '${c.takenBack ? 'was taken back by ${c.back!.refNo}' : c.bill.replacesRef.isEmpty ? 'is for the same service' : 'took the place of ${c.bill.replacesRef}'}.',
  ].join(' ');
}

/// Said when the bill [ref] would stand again beside another cost.
String _besides(CostStep step, String ref) {
  final other = step.costs
      .where((c) => c.stands && c.bill.refNo != ref)
      .map((c) => '${c.bill.refNo}, ${rs(c.bill.amountPkr)},')
      .toList();
  return other.isEmpty
      ? ''
      : ' ${other.join(' and ')} ${other.length == 1 ? 'stands' : 'stand'} '
          'for the same service as well.';
}
