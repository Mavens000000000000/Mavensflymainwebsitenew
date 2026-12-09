/// Saving one service line without undoing somebody else's work, and the
/// outcome every booking transaction returns (design 3.8, 3.9.2).
///
/// ── WHY A THREE-WAY MERGE ──────────────────────────────────────────────
///
/// The service editor used to write the whole booking as it was when the
/// dialog opened. A driver assigned on the board, a cost typed by
/// Accounts or a cancellation made while it was open was silently
/// reverted by the save. Now the save reads the line as it is in the
/// database (`theirs`), compares the editor's result (`mine`) with the
/// line as the editor opened it (`base`), and keeps every key the editor
/// did not change from the database. Where the editor did change a key,
/// its change wins, as a save always has; where both changed it
/// differently, that key is recorded as a conflict for the history.
///
/// ── WHY NO TRANSACTION BODY THROWS ─────────────────────────────────────
///
/// On the web, a Dart error thrown inside a Firestore transaction body
/// reaches the caller boxed in an anonymous JavaScript error, so a typed
/// `catch` never matches and staff read "Dart exception thrown from
/// converted Future". Every body returns a [TxOutcome] instead, and the
/// caller raises a refusal in plain words after the transaction.
library;

import '../../data/models/booking_crm.dart';

/// What a transaction body returns instead of throwing.
sealed class TxOutcome {
  const TxOutcome();
}

/// The writes were made.
final class TxWritten extends TxOutcome {
  const TxWritten();
}

/// Nothing was written; [message] says why, in plain words.
final class TxRefused extends TxOutcome {
  const TxRefused(this.message);
  final String message;
}

/// An error inside the body (a read refused, a bug), kept intact so it is
/// raised after the transaction with its own type and stack.
final class TxFailed extends TxOutcome {
  const TxFailed(this.error, this.stack);
  final Object error;
  final StackTrace stack;
}

/// The result of [mergeLine].
class LineMerge {
  const LineMerge({
    required this.merged,
    this.conflicts = const [],
    this.refusal,
  });

  /// The line to write, as a `BookingComponent.toMap()` map.
  final Map<String, dynamic> merged;

  /// Keys both sides changed differently; the editor's value was kept.
  /// `dates` names the date group, `fields.<key>` a service field.
  final List<String> conflicts;

  /// Non-null: write nothing and show this (data C8).
  final String? refusal;
}

/// The clock text a kind keeps beside its instants, the same keys as the
/// service form's `_clockKeys` (booking_service_form.dart).
const _dateGroupFields = <String, List<String>>{
  'transport': ['serviceDate', 'pickupTime', 'dropoffTime'],
  'groupTicket': [
    'departDate', 'departTime', 'returnDepartDate', 'returnDepartTime',
  ],
};

const _dateGroupTop = ['startAt', 'endAt'];

/// Merges one line three ways (design 3.8).
///
/// [base] is `BookingComponent.toMap()` of the line as the editor opened
/// it, [mine] of the editor's result and [theirs] of the line in the
/// fresh document. [cancelledBy] fills the optional part of the refusal
/// (`Sana K. · 14:12`) when the board cancelled the line.
LineMerge mergeLine({
  required Map<String, dynamic> base,
  required Map<String, dynamic> mine,
  required Map<String, dynamic> theirs,
  String cancelledBy = '',
}) {
  final out = <String, dynamic>{};
  final conflicts = <String>[];
  final groupFields = _dateGroupFields['${mine['kind'] ?? ''}'] ?? const [];

  // 1. The date group is ONE unit (S2): instants and clock text are saved
  //    together, and merging them key by key could keep one side's
  //    startAt with the other side's serviceDate.
  final pBase = _project(base, groupFields);
  final pMine = _project(mine, groupFields);
  final pTheirs = _project(theirs, groupFields);
  final mineChangedDates = !_deepEquals(pMine, pBase);
  final dateSide = mineChangedDates ? mine : theirs;
  if (mineChangedDates &&
      !_deepEquals(pTheirs, pBase) &&
      !_deepEquals(pTheirs, pMine)) {
    conflicts.add('dates');
  }

  // 2. Every other key, one by one.
  final keys = <String>{...base.keys, ...mine.keys, ...theirs.keys};
  for (final k in keys) {
    if (_dateGroupTop.contains(k)) continue;
    if (k == 'id') {
      out['id'] = mine['id'];
      continue;
    }
    if (k == 'fields' &&
        [base, mine, theirs].every((m) => !m.containsKey(k) || m[k] is Map)) {
      final sub = _mergeKeys(
        _asMap(base['fields']),
        _asMap(mine['fields']),
        _asMap(theirs['fields']),
        skip: groupFields.toSet(),
      );
      out['fields'] = sub.merged;
      conflicts.addAll([for (final c in sub.conflicts) 'fields.$c']);
      continue;
    }
    _pick(k, base, mine, theirs, out, conflicts);
  }

  // 3. The date group from the side chosen in step 1, absences included.
  for (final k in _dateGroupTop) {
    if (dateSide.containsKey(k)) out[k] = dateSide[k];
  }
  final sideFields = _asMap(dateSide['fields']);
  final outFields = out['fields'];
  if (outFields is Map<String, dynamic>) {
    for (final k in groupFields) {
      if (sideFields.containsKey(k)) outFields[k] = sideFields[k];
    }
  }

  // 4. Never un-cancel by accident (data C8). A change TO cancelled by
  //    the editor is never refused.
  String? refusal;
  if (theirs['status'] == 'cancelled' &&
      base['status'] != 'cancelled' &&
      mine['status'] != base['status'] &&
      mine['status'] != 'cancelled') {
    final who = cancelledBy.trim();
    refusal = 'This service was cancelled while you were editing'
        '${who.isEmpty ? '' : ' — $who'}. Nothing was saved. Close the '
        'editor and open the service again to see it.';
  }
  return LineMerge(merged: out, conflicts: conflicts, refusal: refusal);
}

/// The next free line id: `c` + (the larger of the highest `c<n>` and the
/// number of lines) + 1. Ids that are not `c<n>` are ignored.
String nextComponentId(List<BookingComponent> lines) {
  var maxN = 0;
  final re = RegExp(r'^c(\d+)$');
  for (final c in lines) {
    final m = re.firstMatch(c.id);
    if (m == null) continue;
    final n = int.tryParse(m[1]!) ?? 0;
    if (n > maxN) maxN = n;
  }
  final top = maxN > lines.length ? maxN : lines.length;
  return 'c${top + 1}';
}

Map<String, dynamic> _asMap(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// The date group's keys present on one side, flattened
/// (`startAt`, `fields.serviceDate`). A missing key stays missing.
Map<String, dynamic> _project(Map<String, dynamic> side, List<String> fields) {
  final f = side['fields'];
  return {
    for (final k in _dateGroupTop)
      if (side.containsKey(k)) k: side[k],
    if (f is Map)
      for (final k in fields)
        if (f.containsKey(k)) 'fields.$k': f[k],
  };
}

({Map<String, dynamic> merged, List<String> conflicts}) _mergeKeys(
  Map<String, dynamic> base,
  Map<String, dynamic> mine,
  Map<String, dynamic> theirs, {
  Set<String> skip = const {},
}) {
  final out = <String, dynamic>{};
  final conflicts = <String>[];
  final keys = <String>{...base.keys, ...mine.keys, ...theirs.keys};
  for (final k in keys) {
    if (skip.contains(k)) continue;
    _pick(k, base, mine, theirs, out, conflicts);
  }
  return (merged: out, conflicts: conflicts);
}

/// Absent equals only absent; present values compare by [_deepEquals].
bool _same(Map<String, dynamic> a, Map<String, dynamic> b, String k) {
  final inA = a.containsKey(k), inB = b.containsKey(k);
  if (!inA || !inB) return inA == inB;
  return _deepEquals(a[k], b[k]);
}

void _pick(
  String k,
  Map<String, dynamic> base,
  Map<String, dynamic> mine,
  Map<String, dynamic> theirs,
  Map<String, dynamic> out,
  List<String> conflicts,
) {
  if (_same(mine, base, k)) {
    // The editor did not change k: keep what the database holds now.
    if (theirs.containsKey(k)) out[k] = theirs[k];
    return;
  }
  // The editor changed k: its intent wins. Absent in mine = removed.
  if (mine.containsKey(k)) out[k] = mine[k];
  if (!_same(theirs, base, k) && !_same(theirs, mine, k)) conflicts.add(k);
}

/// Maps by key set and values, lists by order and values, numbers by
/// value (3 == 3.0), everything else by `==`.
bool _deepEquals(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k)) return false;
      if (!_deepEquals(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
