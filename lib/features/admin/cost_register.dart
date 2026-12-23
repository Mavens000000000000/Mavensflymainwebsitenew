/// Approve, void and un-void for a vendor cost in the Vouchers register.
/// A cost is several entries that only add up together (cost_steps.dart),
/// and another desk may change one of them while the question is on the
/// screen. So the question says all that will happen, and then exactly
/// that is written, or nothing. When the answer to the write is lost the
/// Firestore client runs it again by itself; the second run knows the
/// first, so what is said afterwards is what was written.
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

/// How wide the words of a question are at most: on a laptop the question
/// of a bill was one line of 177 letters across the whole screen.
const double _questionWidth = 460;

/// Approves [t] with all that waits and belongs to it.
Future<void> approveCostEntry(
    BuildContext context, WidgetRef ref, FinTxn t) async {
  final seen = await _entriesOf(context, ref, t);
  if (seen == null || !context.mounted) return;
  final (locked, invoiceRead) = await _lockFor(ref, t, seen);
  if (!context.mounted) return;
  CostStep rule(List<FinTxn> txns) =>
      approvalOf(t, txns, locked: locked, money: rs);
  final step = rule(seen);
  if (step.refused.isNotEmpty) {
    return _say(ScaffoldMessenger.of(context), step.refused, error: true);
  }
  final n = step.changes.length;
  final names = _namesOf(step);
  final bill = costBillRef(t)!;
  final effect = _effectOf(step, _vendorNames(ref));
  final beside = step.moves > 0 ? _besides(step, bill) : '';
  final left = _leftWords(step);
  final sure = await confirmDialog(context,
      title: switch (n) {
        1 => 'Approve voucher $names?',
        2 => 'Approve $names?',
        _ => 'Approve these $n entries?',
      },
      message: n == 1
          ? '${t.refNo == bill ? '${t.voucher.label} of ${rs(t.amountPkr)}' : '${t.refNo}, which cancels $bill, ${rs(t.amountPkr)},'} '
              'will count in balances and reports. $effect$beside$left'
          : '${_storyOf(step)} $names belong together and are approved '
              'together. $effect$beside$left',
      confirmLabel: switch (n) {
        1 => 'Approve',
        2 => 'Approve both',
        _ => 'Approve all $n',
      },
      destructive: false,
      maxWidth: _questionWidth);
  if (!sure || !context.mounted) return;
  await _write(context, ref, seen, step, rule, 'approved',
      invoiceRead: invoiceRead);
}

/// What the ledger takes no change of, for [t]'s cost, and whether the
/// invoice's department could be told at all. It is read from the invoice;
/// an account that may not read invoices (the rules refuse an accounts
/// member whose permission map lacks invoices.view, and judge every write
/// of a cost entry by the invoice's department all the same) takes it from
/// the console's own list of invoices, else from the cost entries of the
/// invoice (deptOfNewestBill). False in the second place when none of the
/// three could tell: then the rules themselves have the last word, and the
/// writer says so.
Future<(CostLock, bool)> _lockFor(
    WidgetRef ref, FinTxn t, List<FinTxn> seen) async {
  final id = t.invoiceId ?? '';
  String? dept;
  if (id.isNotEmpty) {
    dept = await invoiceDeptOf(id) ??
        (ref.read(invoicesProvider).value ?? const [])
            .where((inv) => inv.id == id)
            .firstOrNull
            ?.dept ??
        deptOfNewestBill([
          ...?ref.read(finTxnsProvider).value?.where((x) => x.invoiceId == id),
          ...seen,
        ]);
  }
  return (await costLockFor(dept: dept), id.isEmpty || dept != null);
}

/// The department the invoice [id] has now, by which the ledger's rules
/// judge every entry of its costs; null when this account may not read it,
/// or the line is down.
Future<String?> invoiceDeptOf(String id) async {
  try {
    final inv =
        await FirebaseFirestore.instance.collection('invoices').doc(id).get();
    return inv.data()?['dept'] as String?;
  } catch (_) {
    return null;
  }
}

/// What the ledger takes no change of any more, as its rules say it: an
/// entry dated in a closed month (settings/books), and one that carries
/// another department than [dept], the invoice's now, when that is known.
/// When the books cannot be read nothing is locked for the month: the rules
/// themselves have the last word, and the writer says so.
Future<CostLock> costLockFor({String? dept}) async {
  var open = '';
  try {
    final books =
        await FirebaseFirestore.instance.collection('settings').doc('books').get();
    open = '${books.data()?['closedUntilIso'] ?? ''}';
  } catch (_) {
    // Then the rules themselves have the last word.
  }
  return (x) => x.date.toUtc().toIso8601String().compareTo(open) < 0
      ? CostLocked.closedMonth
      : dept != null && x.dept != dept
          ? CostLocked.otherDepartment
          : null;
}

/// Said when the ledger's rules refuse a write the screen did not foresee.
/// [unread] adds that the invoice itself could not be read beforehand.
/// [correction] is false for a cost being entered now ("Post this cost?",
/// "Post same cost on all", Enter all costs): its invoice can only have
/// changed while the window was open, not after the cost was entered
/// (release 23, round 3).
String ledgerRefusedWords({bool unread = false, bool correction = true}) =>
    'The ledger did not take this. Your account may not have the right to '
    'it, the month of one of these entries is closed, or the '
    '${_categoryReason(correction)}'
    '${unread ? ' (the invoice itself could not be read from this account, so that was not checked beforehand)' : ''}'
    '. Nothing was changed.';

/// The third of the ledger's reasons, for a [correction] or a new cost.
String _categoryReason(bool correction) => correction
    ? 'category of the invoice was changed after this cost was entered'
    : "invoice's category was changed while this window was open";

/// Said when [done] of [n] costs posted as one group are in the ledger and
/// its rules refused the next. What landed stands and is said to stand, so
/// this never says "Nothing was changed"; the rest is posted again, and
/// nothing is entered twice (release 23, round 3).
String groupRefusedWords(int done, int n) =>
    '$done of $n were posted. The ledger did not take the ${_nth(done + 1)}: '
    'your account may not have the right to it, the month of one of these '
    'entries is closed, or the ${_categoryReason(false)}. '
    '${done == 1 ? 'The first stands' : 'The first ${_count(done)} stand'}; '
    'post the rest again, nothing is entered twice.';

const _ordinals = [
  '',
  'first',
  'second',
  'third',
  'fourth',
  'fifth',
  'sixth',
  'seventh',
  'eighth',
  'ninth',
  'tenth',
];
const _counts = [
  '',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
];

/// 'second', 'third', ... '11th', '22nd'.
String _nth(int i) {
  if (i < _ordinals.length) return _ordinals[i];
  final tens = i % 100;
  final suffix = tens >= 11 && tens <= 13
      ? 'th'
      : switch (i % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' };
  return '$i$suffix';
}

/// 'two', 'three', ... '11'.
String _count(int i) => i < _counts.length ? _counts[i] : '$i';

/// The costs [step] leaves as they are, named: what waits of them cannot be
/// approved now and counts nowhere, so that nobody looks for it in the
/// balance.
String _leftWords(CostStep step) => [
      for (final (:cost, :stuck, :why) in step.left)
        cost.takenBack && cost.waiting.length == 2
            ? ' ${cost.bill.refNo} and ${cost.back!.refNo}, which cancels it, '
                'both wait for approval and are left as they are: '
                '${stuck.refNo} cannot be approved now, for ${why.because}. '
                'The two count nowhere.'
            : ' ${stuck.refNo}, ${rs(stuck.amountPkr)}, is left waiting: it '
                'cannot be approved now, for ${why.because}.'
    ].join();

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
  final effect = _effectOf(step, _vendorNames(ref));
  // The bill of the cost pressed, as the list has it.
  final own = step.costs.where((c) => c.bill.refNo == bill).firstOrNull;
  final sure = await confirmDialog(context,
      title: 'Void ${t.refNo}?',
      message: t.refNo != bill
          ? own != null && own.bill.voided
              ? '$bill is voided already, so ${t.refNo} has nothing left to '
                  'cancel. It is voided too. $effect'
              : '${t.refNo} cancels $bill, ${rs(t.amountPkr)}. Without it '
                  'that cost stands again. $effect${_besides(step, bill)}'
          : both
              ? '${_storyOf(step)} The two are voided together. $effect Both '
                  'stay visible for the audit trail.'
              : '${rs(t.amountPkr)} will be excluded from every balance, '
                  'statement and report, but stays visible for the audit '
                  'trail. Entries are voided, never deleted. $effect',
      confirmLabel: both ? 'Void both' : 'Void entry',
      maxWidth: _questionWidth);
  if (!sure || !context.mounted) return false;
  return _write(context, ref, seen, step, rule, 'voided');
}

Future<bool> _unvoid(BuildContext context, WidgetRef ref, FinTxn t) async {
  final seen = await _entriesOf(context, ref, t);
  if (seen == null || !context.mounted) return false;
  final bill = costBillRef(t)!;
  final step = unvoidingOf(t, seen, money: rs);
  if (step.refused.isNotEmpty) {
    _say(ScaffoldMessenger.of(context), step.refused, error: true);
    return false;
  }
  // Brought back beside an entry that counts and cancels it, a bill that
  // waited is approved along: an entry that counts never cancels a bill
  // that waits. The rules take that only from a desk that may approve.
  final approvedAlong = step.changes
      .where((c) => c.approved == true)
      .map((c) => c.entry)
      .firstOrNull;
  if (approvedAlong != null && !ref.read(finPermsProvider).can('approve')) {
    final head = approvedAlong.refNo == t.refNo
        ? '${t.refNo} comes back approved'
        : 'Bringing ${t.refNo} back approves ${approvedAlong.refNo} as well';
    _say(
        ScaffoldMessenger.of(context),
        '$head: ${costReversalRef(bill)}, which cancels it, counts, and an '
        'entry that counts never cancels a bill that waits. Your account '
        'cannot approve entries, so this needs a finance approver. Nothing '
        'was changed.',
        error: true);
    return false;
  }
  final names = _vendorNames(ref);
  final alone = unvoidingOf(t, seen, alone: true, money: rs);
  bool? just = false;
  if (t.refNo == bill && !alone.sameAs(step)) {
    just = await _twoWays(context, t, step, alone, names);
  } else {
    final both = step.changes.where((c) => c.voided == false).length > 1;
    final sure = await confirmDialog(context,
        title: 'Un-void ${t.refNo}?',
        message: _comesBackWords(t, bill, step, names),
        confirmLabel: both ? 'Bring back both' : 'Un-void entry',
        destructive: false,
        maxWidth: _questionWidth);
    if (!sure) return false;
  }
  if (just == null || !context.mounted) return false;
  final only = just;
  return _write(context, ref, seen, only ? alone : step,
      (txns) => unvoidingOf(t, txns, alone: only, money: rs), 'un-voided');
}

/// What un-voiding [t] does, from the step itself: what comes back with it,
/// what then waits for approval, and what is approved along.
String _comesBackWords(
    FinTxn t, String bill, CostStep step, Map<String, String> names) {
  final both = step.changes.where((c) => c.voided == false).length > 1;
  final head = t.refNo != bill
      ? both
          ? '${t.refNo} cancels $bill, ${rs(t.amountPkr)}, and both are '
              'voided. They come back together: one without the other would '
              'leave the vendor\'s balance wrong.'
          : '${t.refNo} cancels $bill, ${rs(t.amountPkr)}, again.'
      : '${t.refNo}, ${rs(t.amountPkr)}, comes back.';
  return '$head${_thenWords(t, bill, step)} ${_effectOf(step, names)}'
      '${t.refNo == bill ? _besides(step, bill) : ''}';
}

/// After the headline about [t]: what then waits for approval, and what is
/// approved along, entry by entry of [step].
String _thenWords(FinTxn t, String bill, CostStep step) {
  final own = step.costs.where((c) => c.bill.refNo == bill).firstOrNull;
  final back = own?.back;
  // The bill as the step leaves it: owed only when it counts then.
  final billChange =
      step.changes.where((c) => c.entry.refNo == bill).firstOrNull;
  final billOwed = own != null &&
      (billChange?.approved ?? own.bill.approved) &&
      !(billChange?.voided ?? own.bill.voided);
  final parts = <String>[];
  for (final c in step.changes) {
    final x = c.entry;
    final comesBack = c.voided == false;
    final approvedNow = c.approved == true;
    final waits = comesBack && !approvedNow && !x.approved;
    if (x.id == t.id) {
      if (waits) {
        parts.add(t.refNo == bill
            ? 'It then waits for approval.'
            : billOwed
                ? 'It then waits for approval, and $bill is owed until it is '
                    'approved.'
                : 'It then waits for approval, as $bill does: the two count '
                    'nowhere until both are approved.');
      } else if (approvedNow) {
        final counts = back == null
            ? ''
            : ': ${back.refNo}, which cancels it, counts already';
        parts.add('It is approved at once$counts.');
      }
      continue;
    }
    if (comesBack && approvedNow) {
      parts.add('${x.refNo} comes back with it and is approved.');
    } else if (comesBack) {
      parts.add('${x.refNo} comes back with it'
          '${waits ? ' and then waits for approval' : ''}.');
    } else if (approvedNow) {
      parts.add('${x.refNo} is approved with it.');
    }
  }
  return parts.isEmpty ? '' : ' ${parts.join(' ')}';
}

/// What bringing back both halves of a cost does to it.
String _bothBackWords(CostStep both) => both.moves == 0
    ? 'the cost stays cancelled.'
    : 'the entry that cancels it still waits for approval, and the cost is '
        'owed until then.';

/// A cost that was cancelled and then voided with the entry that did it
/// can come back in two ways: true for the cost alone, null for neither.
Future<bool?> _twoWays(BuildContext context, FinTxn t, CostStep both,
        CostStep alone, Map<String, String> names) =>
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Un-void ${t.refNo}?'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _questionWidth),
          child: SingleChildScrollView(
            child: Text(
                '${t.refNo}, ${rs(t.amountPkr)}, was cancelled by '
                '${costReversalRef(t.refNo)}, and both are voided.\n\n'
                'Bring back both: ${_bothBackWords(both)} '
                '${_effectOf(both, names)}\n\n'
                'Only the cost: it stands again.'
                '${_thenWords(t, t.refNo, alone)} '
                '${_effectOf(alone, names)}${_besides(alone, t.refNo)}',
                style: AppType.body()),
          ),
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
  final txns = ref.read(finTxnsProvider).value ?? await _costEntriesOf(bill);
  if (txns == null) {
    _say(
        messenger,
        'Could not read the entries that belong to ${t.refNo}. A cost and '
        'the entry that cancels it go together. Nothing was changed. Try '
        'again in a moment.',
        error: true);
    return null;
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

/// Said when the cost entries of [of] (a bill, or an invoice) could not be
/// read from the database after a question was answered. The list behind
/// the screen may lag behind another desk's write, so it is no leave to
/// write: nothing is (release 23, round 3).
String entriesUnreadWords(String of) =>
    'Could not read the entries that belong to $of. Nothing was changed. Try '
    'again in a moment.';

/// The cost entries of [bill]'s invoice as the database has them now; null
/// when it does not answer.
Future<List<FinTxn>?> _costEntriesOf(String bill) async {
  final from = costPrefixOf(bill);
  try {
    final got = await FirebaseFirestore.instance
        .collection('finTxns')
        .where('refNo', isGreaterThanOrEqualTo: from)
        .where('refNo', isLessThan: '$from\uf8ff')
        .get();
    return [for (final d in got.docs) FinTxn.fromMap(d.id, d.data())];
  } catch (_) {
    return null;
  }
}

const _noAnswer = 'No answer came back, so this may have gone through '
    'already. ';

/// Writes [asked] to the ledger and says so. The entries are read again in
/// the same go, and where they no longer stand as they did for the
/// question, nothing is written. True when it was. [invoiceRead] is false
/// when the invoice's department could not be told beforehand.
Future<bool> _write(BuildContext context, WidgetRef ref, List<FinTxn> seen,
    CostStep asked, _Rule rule, String done,
    {bool invoiceRead = true}) async {
  final messenger = ScaffoldMessenger.of(context);
  final own = asked.changes.first.entry;
  final bill = costBillRef(own)!;
  if (asked.moves > 0) {
    // Another cost may have been entered for the service since. The
    // entries are read from the database, not from the desk's own list,
    // which may lag behind another desk's write while the question was
    // open. When the database does not answer, the list is no leave to
    // write: it may be the lagging one (release 23, round 3).
    final listed = await _costEntriesOf(bill);
    if (!context.mounted) return false;
    if (listed == null) {
      _say(messenger, entriesUnreadWords(bill), error: true);
      return false;
    }
    final now = rule([
      for (final c in costsWith(bill, listed)) ...[c.bill, ?c.back]
    ]);
    if (now.refused.isEmpty && _besides(now, bill) != _besides(asked, bill)) {
      _say(
          messenger,
          'Another cost of this service changed on another desk while the '
          'question was open.'
          '${_besides(now, bill)} Nothing was changed. Look at the cost '
          'again.',
          error: true);
      return false;
    }
  }
  final repo = ref.read(adminRepoProvider);
  final said = _saidOf(asked, done);
  var refused = '';
  final answered = await runGuarded(context, () async {
    try {
      refused = await commitCostStep(seen, asked, rule,
          by: ref.read(finPermsProvider).email);
    } catch (e) {
      if (e is FirebaseException && e.code == 'permission-denied') rethrow;
      // The line went down, or the answer did not come in time: the write
      // may have gone through all the same.
      refused = '${_noAnswer}Check your connection, and look at '
          '${_namesOf(asked)} before you try again.';
    }
  }, denied: ledgerRefusedWords(unread: !invoiceRead), messenger: messenger);
  if (!answered) return false;
  if (refused.isNotEmpty) {
    _say(messenger, refused, error: true);
    if (refused.startsWith(_noAnswer)) {
      // The write may be in the ledger: the trail says that it was sent.
      try {
        await repo.logChange(
            action: 'save',
            summary: '$said? Sent, but no answer came back: the ledger may '
                'hold it');
      } catch (_) {
        // Best effort, like every note.
      }
    }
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

/// '' when [asked] is in the ledger as asked, else why not. The reason is
/// handed back, not thrown: on the web an error loses its words inside a
/// transaction. When the answer to a run is lost, the Firestore client runs
/// the body again by itself; the second run finds the entries as asked and
/// says '' too, for this very press did it.
///
/// [by] is written on what is voided, with the time, as every other void
/// says it: the VOID box of an entry tells who voided it and when. What
/// comes back carries neither.
@visibleForTesting
Future<String> commitCostStep(List<FinTxn> seen, CostStep asked,
    CostStep Function(List<FinTxn> txns) rule, {String by = ''}) {
  final db = FirebaseFirestore.instance;
  final txns = db.collection('finTxns');
  final ids = {
    for (final x in seen) x.id,
    // An entry that cancels a bill may have come in since.
    for (final x in seen)
      if (x.voucher == VoucherType.bill &&
          !seen.any((y) => y.refNo == costReversalRef(x.refNo)))
        costDocId(costReversalRef(x.refNo)),
  };
  // True once a run of the body reached its writes.
  var sent = false;
  return db.runTransaction((tx) async {
    final now = <FinTxn>[];
    for (final id in ids) {
      final d = await tx.get(txns.doc(id));
      if (d.data() case final data?) now.add(FinTxn.fromMap(id, data));
    }
    if (sent &&
        asked.changes.every((c) => now.any((t) =>
            t.id == c.entry.id &&
            t.approved == (c.approved ?? c.entry.approved) &&
            t.voided == (c.voided ?? c.entry.voided)))) {
      return '';
    }
    final step = rule(now);
    if (step.refused.isNotEmpty) return step.refused;
    if (!step.sameAs(asked)) {
      return '${_namesOf(asked)} changed on another desk while the question '
          'was open. Nothing was changed. Look at the cost again.';
    }
    sent = true;
    final at = DateTime.now().toUtc().toIso8601String();
    for (final (:entry, :approved, :voided) in step.changes) {
      tx.update(txns.doc(entry.id), {
        'approved': ?approved,
        'voided': ?voided,
        if (voided != null) 'voidedBy': voided ? by : null,
        if (voided != null) 'voidedAt': voided ? at : null,
      });
    }
    return '';
  });
}

void _say(ScaffoldMessengerState messenger, String words,
        {bool error = false}) =>
    messenger.showSnackBar(SnackBar(
        backgroundColor: error ? cc.error : null, content: Text(words)));

/// The vendors by their account, for the words of a question.
Map<String, String> _vendorNames(WidgetRef ref) =>
    {for (final p in ref.read(partiesProvider).value ?? const []) p.id: p.name};

/// "X-COST-1 and X-COST-1-REV": the entries of [step].
String _namesOf(CostStep step) =>
    _join([for (final c in step.changes) c.entry.refNo]);

String _join(List<String> names) => names.length < 2
    ? names.join()
    : '${names.take(names.length - 1).join(', ')} and ${names.last}';

/// What the step did, for the bar and the log: "Voucher X approved",
/// "Vouchers X and Y voided", "Voucher X un-voided; Y approved". An un-void
/// names apart what came back and what was only approved along.
String _saidOf(CostStep step, String done) {
  if (done != 'un-voided') {
    return '${step.changes.length == 1 ? 'Voucher' : 'Vouchers'} '
        '${_namesOf(step)} $done';
  }
  final back = [
    for (final c in step.changes)
      if (c.voided == false) c.entry.refNo
  ];
  final backAndApproved =
      step.changes.any((c) => c.voided == false && c.approved == true);
  final along = [
    for (final c in step.changes)
      if (c.voided != false && c.approved == true) c.entry.refNo
  ];
  return [
    '${back.length == 1 ? 'Voucher' : 'Vouchers'} ${_join(back)} un-voided'
        '${backAndApproved ? ' and approved' : ''}',
    if (along.isNotEmpty) '${_join(along)} approved'
  ].join('; ');
}

/// By how much the step moves what the vendor is owed. When a cost went
/// from one vendor to another, one sentence for each, by name.
String _effectOf(CostStep step, Map<String, String> names) {
  String words(num moves, String whom) => switch (moves) {
        0 => "$whom's balance does not change.",
        > 0 => '$whom is owed ${rs(moves)} more.',
        _ => '$whom is owed ${rs(-moves)} less.'
      };
  final vendors = [
    for (final p in step.parties)
      if (step.movesOf(p) != 0) p
  ]..sort((a, b) => step.movesOf(a).compareTo(step.movesOf(b)));
  if (vendors.length < 2) return words(step.moves, 'The vendor');
  final mine = step.costs.first.bill.partyId;
  return [
    for (final p in vendors)
      words(
          step.movesOf(p),
          names[p] ??
              (p == mine ? 'The vendor of this bill' : 'The vendor before'))
  ].join(' ');
}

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
          '${c.takenBack ? 'was cancelled by ${c.back!.refNo}' : c.bill.replacesRef.isEmpty ? 'is for the same service' : 'took the place of ${c.bill.replacesRef}'}.',
  ].join(' ');
}

/// Said when the bill [ref] would stand beside another cost of the same
/// place: one that stands, or one still owed because the entry that
/// cancels it only waits. A cost the step itself touches is told of in
/// its story, not here.
String _besides(CostStep step, String ref) {
  final own = step.costs.where((c) => c.bill.refNo == ref).firstOrNull?.bill;
  final other = step.costs
      .where((c) =>
          c.bill.refNo != ref &&
          own != null &&
          sameCostPlace(own, c.bill) &&
          (c.stands ||
              // Still owed: what cancels it waits for approval.
              c.bill.approved && c.takenBack && !c.back!.approved) &&
          !step.changes
              .any((x) => x.entry.id == c.bill.id || x.entry.id == c.back?.id))
      .map((c) => '${c.bill.refNo}, ${rs(c.bill.amountPkr)},')
      .toList();
  return other.isEmpty
      ? ''
      : ' ${other.join(' and ')} ${other.length == 1 ? 'stands' : 'stand'} '
          'for the same service as well.';
}
