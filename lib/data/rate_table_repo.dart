/// The rate table in Firestore: the two documents, the owner's save and
/// the weekly reminder. Every decision is made by the pure functions of
/// `models/rate_table.dart`; this file only reads and writes.
///
/// ── TWO DOCUMENTS, ONE TRANSACTION ────────────────────────────────────
///
/// `settings/fxRates` holds the rates in force and `settings/fxRatesLog`
/// the history. Both live under `settings/`, the only place a document
/// every staff login can read and only the owner logins can write exists
/// under today's rules; a history sub-collection or a new collection is
/// refused even to the owner. One save writes both in one transaction:
/// the whole next table, and one entry appended to the history. The
/// transaction reads the table first, so a save made from a form opened
/// on an older version is refused in words instead of overwriting the
/// rates someone else saved meanwhile.
///
/// ── THE TRANSACTION BODY NEVER THROWS ─────────────────────────────────
///
/// On the web a Dart error thrown inside a transaction body reaches the
/// caller as an anonymous JavaScript error ("Dart exception thrown from
/// converted Future"), so a refusal would read as gibberish. The body
/// catches everything and returns an outcome; the refusal is raised in
/// plain words after the transaction, as [RateSaveRefused].
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/admin/admin_providers.dart' show AdminRepo;
import 'firebase/firebase_bootstrap.dart';
import 'models/cms_models.dart' show StaffMember;
import 'models/fx.dart' show FxRates;
import 'models/rate_table.dart';

/// `settings/fxRates`, as it changes. [RateTable.empty] when Firebase is
/// off.
final rateTableProvider = StreamProvider<RateTable>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(RateTable.empty);
  return FirebaseFirestore.instance
      .doc(kRateTablePath)
      .snapshots()
      .map((d) => RateTable.fromMap(d.data()));
});

/// `settings/fxRatesLog`: every save, oldest first, as stored. An entry
/// that is not a map is skipped.
final rateHistoryProvider = StreamProvider<List<RateLogEntry>>((ref) {
  if (!FirebaseBootstrap.initialized) {
    return Stream.value(const <RateLogEntry>[]);
  }
  return FirebaseFirestore.instance
      .doc(kRateLogPath)
      .snapshots()
      .map((d) => _entriesOf(d.data()));
});

/// `settings/currencyRates`: the procurement desk's old table, read only.
/// Nothing in the console writes it any more; it is kept as history.
final legacyDeskRatesProvider = StreamProvider<FxRates>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(FxRates.empty);
  return FirebaseFirestore.instance
      .doc(kLegacyDeskRatesPath)
      .snapshots()
      .map((d) => FxRates.fromSettings(d.data()));
});

List<RateLogEntry> _entriesOf(Map<String, dynamic>? log) {
  final raw = log?['entries'];
  if (raw is! List) return const [];
  return [
    for (final e in raw)
      if (e is Map)
        RateLogEntry.fromMap({for (final kv in e.entries) '${kv.key}': kv.value}),
  ];
}

/// How many entries the history holds: the list itself when it is one,
/// otherwise the stored count.
int _entryCount(Map<String, dynamic>? log) {
  final raw = log?['entries'];
  if (raw is List) return raw.length;
  final count = log?['count'];
  return count is int && count > 0 ? count : 0;
}

/// One read of `settings/fxRates`. [RateTable.empty] when Firebase is
/// off; a failed read throws, so the caller can say the rates could not
/// be loaded instead of using a rate nobody typed.
Future<RateTable> fetchRateTable() async {
  if (!FirebaseBootstrap.initialized) return RateTable.empty;
  final snap = await FirebaseFirestore.instance.doc(kRateTablePath).get();
  return RateTable.fromMap(snap.data());
}

/// A save refused in plain words; nothing was written. [toString] is the
/// message itself, so a caller that prints the error prints the sentence.
class RateSaveRefused implements Exception {
  const RateSaveRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

const _denied = 'Nothing was saved. Only the owner accounts can change '
    'rates until the new database rules are published.';
const _historyFull = 'The rate history is full. Ask for it to be moved to '
    'a new page before saving.';

/// The whole decision of one save, from the two documents as the
/// transaction read them: refused when the history already holds
/// [kRateHistoryCap] entries, otherwise whatever [applyRateEdit] says
/// (the entry's kind: a save that changes only a cushion is a `change`
/// carrying `cushionFrom`, design 10.2). [count] is the number of history
/// entries after the save.
@visibleForTesting
({RateEditOutcome outcome, int count}) planRateSave({
  required Map<String, dynamic>? table,
  required Map<String, dynamic>? log,
  required RateEdit edit,
  required String by,
  required String byName,
  required DateTime now,
}) {
  final entries = _entryCount(log);
  if (entries >= kRateHistoryCap) {
    return (outcome: const RateEditRefused(_historyFull), count: entries);
  }
  return (
    outcome: applyRateEdit(RateTable.fromMap(table), edit,
        by: by, byName: byName, now: now),
    count: entries + 1,
  );
}

sealed class _Tx {
  const _Tx();
}

class _TxWritten extends _Tx {
  const _TxWritten(this.entry);
  final RateLogEntry entry;
}

class _TxRefused extends _Tx {
  const _TxRefused(this.message);
  final String message;
}

class _TxFailed extends _Tx {
  const _TxFailed(this.error, this.stack);
  final Object error;
  final StackTrace stack;
}

/// The owner's save: the next table and one history entry, in one
/// transaction that re-reads both documents.
///
/// Returns the entry written. Throws [RateSaveRefused] with the sentence
/// to show when the edit is refused, when the history is full, or when
/// the rules refuse the write (only the owner logins can save rates under
/// today's rules); any other failure is rethrown as it came. After the
/// commit, one activity line per changed number (market rate, agency ROE,
/// cushion: [rateActivityLines]), best effort: a failed activity line
/// never un-reports a save that landed.
///
/// The entry tells the rates screen what the save was: its `kind`, and
/// [RateLogEntry.cushionOnlyCodes] for a save in which only cushions
/// changed.
Future<RateLogEntry> saveRateEdit(
  RateEdit edit, {
  required StaffMember me,
  required AdminRepo audit,
}) async {
  final db = FirebaseFirestore.instance;
  final tableRef = db.doc(kRateTablePath);
  final logRef = db.doc(kRateLogPath);
  final _Tx outcome;
  try {
    outcome = await db.runTransaction<_Tx>((tx) async {
      try {
        final table = await tx.get(tableRef);
        final log = await tx.get(logRef);
        final plan = planRateSave(
          table: table.data(),
          log: log.data(),
          edit: edit,
          by: me.email,
          byName: me.name,
          now: DateTime.now(),
        );
        switch (plan.outcome) {
          case RateEditRefused(:final message):
            return _TxRefused(message);
          case RateEditApplied(:final next, :final entry):
            tx.set(tableRef, next.toMap());
            tx.set(
                logRef,
                <String, Object?>{
                  'schema': 1,
                  'count': plan.count,
                  'updatedAt': entry.at,
                  'entries': FieldValue.arrayUnion([entry.toMap()]),
                },
                SetOptions(merge: true));
            return _TxWritten(entry);
        }
      } catch (e, st) {
        // Never thrown across the JavaScript boundary: raised below.
        return _TxFailed(e, st);
      }
    });
  } on FirebaseException catch (e) {
    // The commit itself refused by the rules.
    if (e.code == 'permission-denied') throw const RateSaveRefused(_denied);
    rethrow;
  }
  switch (outcome) {
    case _TxWritten(:final entry):
      await _logChanges(entry, audit);
      return entry;
    case _TxRefused(:final message):
      throw RateSaveRefused(message);
    case _TxFailed(:final error, :final stack):
      if (error is FirebaseException && error.code == 'permission-denied') {
        throw const RateSaveRefused(_denied);
      }
      Error.throwWithStackTrace(error, stack);
  }
}

/// One activity line of a save: what [AdminRepo.logChange] is called with,
/// under `action: 'rates'`.
typedef RateActivityLine = ({
  String summary,
  String field,
  String? from,
  String to,
});

/// "SAR agency ROE 76.00 › 76.50", or "SAR agency ROE 76.50 (first rate)"
/// on the first save.
RateActivityLine _rateLine(String code, String what, String key,
        double? from, double to) =>
    (
      summary: from == null
          ? '$code $what ${formatRate(to)} (first rate)'
          : '$code $what ${formatRate(from)} › ${formatRate(to)}',
      field: 'settings/fxRates.$key.$code',
      from: from == null ? null : formatRate(from),
      to: formatRate(to),
    );

/// "SAR cushion 1.50 › 2.00": both figures as rupees to 2 decimals
/// (design 10.2). Null when the save did not change the cushion; never on
/// the first save, which had no cushion before it.
RateActivityLine? _cushionLine(RateChange c) {
  final from = c.cushionFrom;
  if (from == null || !c.cushionMoved) return null;
  return (
    summary: '${c.code} cushion ${formatCushion(from)} › '
        '${formatCushion(c.cushion)}',
    field: 'settings/fxRates.cushion.${c.code}',
    from: formatCushion(from),
    to: formatCushion(c.cushion),
  );
}

/// The activity lines of a saved entry: one per changed number, in the
/// order of its changes (SAR, USD, AED) and, within a currency, market
/// rate, agency ROE, cushion. A save that changes only a cushion writes
/// that cushion's line alone; a review writes none.
@visibleForTesting
List<RateActivityLine> rateActivityLines(RateLogEntry entry) => [
      for (final c in entry.changes) ...[
        if (c.marketMoved)
          _rateLine(c.code, 'market rate', 'market', c.marketFrom, c.marketTo),
        if (c.agencyMoved)
          _rateLine(c.code, 'agency ROE', 'agency', c.agencyFrom, c.agencyTo),
        ?_cushionLine(c),
      ],
    ];

Future<void> _logChanges(RateLogEntry entry, AdminRepo audit) async {
  for (final line in rateActivityLines(entry)) {
    await _bestEffort(() => audit.logChange(
          action: 'rates',
          summary: line.summary,
          field: line.field,
          from: line.from,
          to: line.to,
        ));
  }
}

Future<void> _bestEffort(Future<void> Function() write) async {
  try {
    await write();
  } catch (_) {
    // The rates are saved and the history entry is written; only this
    // activity line is missing.
  }
}

/// Reminder ids written by this browser session.
final Set<String> _remindersWritten = <String>{};

/// Writes the weekly bell item of [rateReminderFor] when the table is
/// live and a currency is review due: a merge-set on its fixed id, once
/// per id per browser session, in-app only (no outbox copy, so no
/// WhatsApp, push or e-mail). Best effort: errors are swallowed. Nothing
/// happens when Firebase is off.
Future<void> remindIfRatesStale(RateTable table, {DateTime? now}) async {
  if (!FirebaseBootstrap.initialized) return;
  final reminder = rateReminderFor(table, now ?? DateTime.now());
  if (reminder == null || !_remindersWritten.add(reminder.id)) return;
  try {
    await FirebaseFirestore.instance
        .collection('notifications')
        .doc(reminder.id)
        .set(reminder.data, SetOptions(merge: true));
  } catch (_) {
    // A reminder that could not be written changes nothing for the
    // person at the screen; the amber state is on the screen already.
  }
}
