/// What the two operations boards store and read: the steps, the board
/// state kept in `ops.<componentId>` on a booking, and the saved drivers
/// (design sections 1.2-1.6, 2.1, 2.3).
///
/// Board state is a top-level map on the booking that `toMap()` never
/// writes, so no console save can erase or revert it. Everything here
/// reads that map TOLERANTLY: it is client-writable and unvalidated, and
/// one odd value must never throw inside the shared booking stream.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../../data/models/booking_crm.dart';
import 'ops_time.dart';

/// The Transport board's status of one trip. Never stored in the line.
enum TripStep {
  requested('requested', 'Requested'),
  driverAssigned('driverAssigned', 'Driver assigned'),
  onTheWay('onTheWay', 'On the way'),
  pickedUp('pickedUp', 'Picked up'),
  dropped('dropped', 'Dropped'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled'),
  noShow('noShow', 'No-show'),
  declined('declined', 'Declined');

  const TripStep(this.id, this.label);
  final String id, label;

  /// The open tier: still to happen or happening.
  bool get isOpen =>
      this == TripStep.requested ||
      this == TripStep.driverAssigned ||
      this == TripStep.onTheWay ||
      this == TripStep.pickedUp;

  static TripStep? byId(String? id) {
    for (final s in TripStep.values) {
      if (s.id == id) return s;
    }
    return null;
  }
}

/// The Hotel board's status of one stay.
enum StayStep {
  reserved('reserved', 'Reserved'),
  confirmed('confirmed', 'Confirmed'),
  checkedIn('checkedIn', 'Checked in'),
  checkedOut('checkedOut', 'Checked out'),
  noShow('noShow', 'No-show'),
  leftEarly('leftEarly', 'Left early'),
  cancelled('cancelled', 'Cancelled'),
  declined('declined', 'Declined');

  const StayStep(this.id, this.label);
  final String id, label;

  /// Reserved or Confirmed: nobody has marked the stay yet (C8).
  bool get notMarked => this == StayStep.reserved || this == StayStep.confirmed;

  bool get isClosed =>
      this == StayStep.cancelled ||
      this == StayStep.declined ||
      this == StayStep.noShow;

  static StayStep? byId(String? id) {
    for (final s in StayStep.values) {
      if (s.id == id) return s;
    }
    return null;
  }
}

/// The words a trip's `ops.<cid>.status` may hold. Anything else is
/// ignored when read.
const Set<String> kTripOpsStatuses = {
  'onTheWay', 'pickedUp', 'dropped', 'completed', 'noShow',
};

/// The words a stay's `ops.<cid>.status` may hold.
const Set<String> kStayOpsStatuses = {
  'checkedIn', 'checkedOut', 'noShow', 'leftEarly',
};

String _str(Object? v) => v is String ? v : '';

DateTime? _instant(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toUtc() : null;

/// `String(v || "")`, as the server reads a stored `day`
/// (functions/board-alerts.js): '' for a value JavaScript counts as
/// false (absent, false, 0, NaN, ''), otherwise the text JavaScript makes
/// of it. Only two things about the result matter, whether it is empty
/// and whether it is the line's date, and on both the two sides agree.
String _serverText(Object? v) {
  final falsy = v == null ||
      v == false ||
      v == '' ||
      (v is num && (v == 0 || v.isNaN));
  return falsy ? '' : _jsText(v);
}

/// JavaScript's `String(v)` for a value of a Firestore read: a list is
/// its items joined with `,` (an absent item is ''), a map is
/// `[object Object]`; any other value is never empty and never a date.
String _jsText(Object? v) => switch (v) {
      null => '',
      String s => s,
      List l => l.map(_jsText).join(','),
      Map _ => '[object Object]',
      _ => '$v',
    };

/// One change made from a board (`ops.<cid>.history[]`, design 1.4).
@immutable
class OpsHistoryEntry {
  const OpsHistoryEntry({
    this.action = '',
    this.from = '',
    this.to = '',
    this.at,
    this.by = '',
    this.byName = '',
    this.reason = '',
    this.driverName = '',
    this.driverContact = '',
    this.driverVehicle = '',
    this.prevDriverName = '',
    this.prevDriverContact = '',
    this.prevLineStatus = '',
    this.restoredLineStatus = '',
    this.leftOn = '',
  });

  final String action, from, to, by, byName, reason;
  final DateTime? at;
  final String driverName, driverContact, driverVehicle, prevDriverName,
      prevDriverContact;
  final String prevLineStatus, restoredLineStatus, leftOn;

  /// Tolerant: a missing or odd value reads as '' (or a null `at`).
  factory OpsHistoryEntry.fromMap(Map<dynamic, dynamic> m) => OpsHistoryEntry(
        action: _str(m['action']),
        from: _str(m['from']),
        to: _str(m['to']),
        at: _instant(m['at']),
        by: _str(m['by']),
        byName: _str(m['byName']),
        reason: _str(m['reason']),
        driverName: _str(m['driverName']),
        driverContact: _str(m['driverContact']),
        driverVehicle: _str(m['driverVehicle']),
        prevDriverName: _str(m['prevDriverName']),
        prevDriverContact: _str(m['prevDriverContact']),
        prevLineStatus: _str(m['prevLineStatus']),
        restoredLineStatus: _str(m['restoredLineStatus']),
        leftOn: _str(m['leftOn']),
      );
}

/// A staff note on a line (`ops.<cid>.notes[]`). Never edited or deleted
/// from the board.
@immutable
class OpsNote {
  const OpsNote({
    this.at,
    this.by = '',
    this.byName = '',
    this.headline = '',
    this.text = '',
  });

  final DateTime? at;
  final String by, byName, headline, text;

  factory OpsNote.fromMap(Map<dynamic, dynamic> m) => OpsNote(
        at: _instant(m['at']),
        by: _str(m['by']),
        byName: _str(m['byName']),
        headline: _str(m['headline']),
        text: _str(m['text']),
      );
}

/// `ops.<cid>` of one line, read tolerantly.
@immutable
class LineOps {
  const LineOps({
    this.status = '',
    this.statusText = '',
    this.day,
    this.dayText = '',
    this.statusAt,
    this.checkedInAt,
    this.checkedOutAt,
    this.statusBy = '',
    this.statusByName = '',
    this.reason = '',
    this.leftOn,
    this.history = const [],
    this.notes = const [],
  });

  /// The stored step: '' when absent or not a board word (the trip and
  /// stay words together; each derivation keeps only its own).
  final String status;

  /// The stored `status` when it is a string, else '' (design 1.2, lead
  /// decision L4), exactly as the server reads it:
  /// `typeof o.status === "string" ? o.status : ""` in
  /// functions/board-alerts.js. A string the board does not know
  /// ('bogus') is kept here, and a list, a map, a number or a boolean
  /// reads as ''. L2's stale-step deletion keys on this.
  final String statusText;

  /// The line's day at the last state-changing press (C14).
  final OpsDay? day;

  /// `day` as the server reads it, `String(day || "")` in JavaScript: ''
  /// when absent or a value JavaScript counts as false. Any other value
  /// that is not the line's date, a map or a list included, counts as
  /// "another day" here exactly as it does on the server.
  final String dayText;

  final DateTime? statusAt, checkedInAt, checkedOutAt;
  final String statusBy, statusByName, reason;

  /// The real leaving date of a Left early stay.
  final OpsDay? leftOn;

  /// Stored order.
  final List<OpsHistoryEntry> history;

  /// Stored order.
  final List<OpsNote> notes;

  static const LineOps none = LineOps();

  /// Never throws: anything that is not a map reads as [none]; history
  /// and note items that are not maps are skipped.
  factory LineOps.fromMap(Object? raw) {
    if (raw is! Map) return none;
    final s = raw['status'];
    final status = s is String &&
            (kTripOpsStatuses.contains(s) || kStayOpsStatuses.contains(s))
        ? s
        : '';
    final dayText = _serverText(raw['day']);
    final h = raw['history'];
    final n = raw['notes'];
    return LineOps(
      status: status,
      statusText: _str(s),
      day: OpsDay.tryParse(dayText),
      dayText: dayText,
      statusAt: _instant(raw['statusAt']),
      checkedInAt: _instant(raw['checkedInAt']),
      checkedOutAt: _instant(raw['checkedOutAt']),
      statusBy: _str(raw['statusBy']),
      statusByName: _str(raw['statusByName']),
      reason: _str(raw['reason']),
      leftOn: OpsDay.tryParse(_str(raw['leftOn'])),
      history: [
        if (h is List)
          for (final e in h)
            if (e is Map) OpsHistoryEntry.fromMap(e),
      ],
      notes: [
        if (n is List)
          for (final e in n)
            if (e is Map) OpsNote.fromMap(e),
      ],
    );
  }

  /// The board state of line [cid] on [b].
  static LineOps of(ConfirmedBooking b, String cid) => LineOps.fromMap(b.ops[cid]);

  /// Whether the stored step was marked on [lineDay], the line's current
  /// day: a step stamped with another day belongs to a trip or stay that
  /// was moved on the booking afterwards and is ignored (C14). A step
  /// with no stamp (none was ever written) counts.
  bool markedOn(OpsDay? lineDay) =>
      dayText.isEmpty || (day != null && day == lineDay);

  /// The history entry with the greatest `at` (the later one on a tie).
  OpsHistoryEntry? get lastChange => _latestWhere((_) => true);

  /// The latest history entry whose action is [action].
  OpsHistoryEntry? latestAction(String action) =>
      _latestWhere((e) => e.action == action);

  /// The latest history entry whose `to` is [to].
  OpsHistoryEntry? latestTo(String to) => _latestWhere((e) => e.to == to);

  OpsHistoryEntry? _latestWhere(bool Function(OpsHistoryEntry e) test) {
    OpsHistoryEntry? best;
    for (final e in history) {
      final at = e.at;
      if (at == null || !test(e)) continue;
      if (best == null || !at.isBefore(best.at!)) best = e;
    }
    return best;
  }

  /// The note with the greatest `at` (the later one on a tie).
  OpsNote? get latestNote {
    OpsNote? best;
    for (final e in notes) {
      final at = e.at;
      if (at == null) continue;
      if (best == null || !at.isBefore(best.at!)) best = e;
    }
    return best;
  }

  /// The latest of `statusAt`, every history `at` and every note `at`.
  DateTime? get freshness {
    DateTime? best;
    void see(DateTime? t) {
      if (t != null && (best == null || t.isAfter(best!))) best = t;
    }

    see(statusAt);
    for (final e in history) {
      see(e.at);
    }
    for (final e in notes) {
      see(e.at);
    }
    return best;
  }
}

/// The supplier statuses a board undo may put back (T15, H10). Never
/// cancelled or declined, never an unknown word.
const Set<String> kRestorableLineStatuses = {
  'draft', 'requested', 'confirmed', 'waitlisted',
};

/// Whether the board may undo the cancel of [line] on [b]: the board
/// cancelled it (a `cancel` entry in its history), it knows what the line
/// was before, and nothing has saved the booking since. A cancel writes
/// the booking's `updatedAt` as the entry's own `at`, so any later save
/// makes the entry stale (data C2).
bool boardCancelUndoable(
    ConfirmedBooking b, BookingComponent line, LineOps ops) {
  if (b.stage == BookingStage.cancelled) return false;
  if (line.status != ComponentStatus.cancelled) return false;
  final entry = ops.latestAction('cancel');
  final at = entry?.at;
  final updated = b.updatedAt;
  if (entry == null || at == null || updated == null) return false;
  if (!kRestorableLineStatuses.contains(entry.prevLineStatus)) return false;
  return updated.isAtSameMomentAs(at);
}

/// Who pressed: the signed-in staff member's email and display name.
@immutable
class OpsActor {
  const OpsActor(this.email, this.name);
  final String email, name;
}

/// A press refused in plain words. Raised only AFTER a transaction has
/// returned (design 3.9.2), so it reaches the caller as itself on the web.
class OpsConflict implements Exception {
  const OpsConflict(this.message);
  final String message;
  @override
  String toString() => message;
}

/// One driver of `settings/transportDrivers` (design 1.6).
@immutable
class SavedDriver {
  const SavedDriver({
    required this.id,
    required this.name,
    required this.phone,
    this.vehicle = '',
    this.active = true,
  });

  final String id, name, phone, vehicle;

  /// Inactive drivers are not offered in Assign driver.
  final bool active;

  factory SavedDriver.fromMap(Map<dynamic, dynamic> m) => SavedDriver(
        id: _str(m['id']).trim(),
        name: _str(m['name']).trim(),
        phone: _str(m['phone']).trim(),
        vehicle: _str(m['vehicle']).trim(),
        active: m['active'] != false,
      );

  Map<String, Object> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'vehicle': vehicle,
        'active': active,
      };

  SavedDriver copyWith({String? name, String? phone, String? vehicle,
          bool? active}) =>
      SavedDriver(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        vehicle: vehicle ?? this.vehicle,
        active: active ?? this.active,
      );

  /// The list in a `settings/transportDrivers` document. A missing
  /// document is an empty list; items that are not maps, or carry no id,
  /// are skipped.
  static List<SavedDriver> listFrom(Map<String, dynamic>? doc) {
    final raw = doc?['drivers'];
    if (raw is! List) return const [];
    return [
      for (final m in raw)
        if (m is Map && _str(m['id']).trim().isNotEmpty) SavedDriver.fromMap(m),
    ];
  }
}

/// Where a driver choice came from in the Assign dialog.
enum DriverSource { saved, recent, typed }

/// The driver a press puts on a trip. Every choice carries a phone of at
/// least 7 digits (S9), so a stored phone is only ever replaced by a
/// real one.
@immutable
class DriverChoice {
  const DriverChoice({
    required this.name,
    required this.phone,
    this.vehicle = '',
    this.source = DriverSource.typed,
    this.savedId = '',
  });

  /// 2-60 characters.
  final String name;

  /// At least 7 digits.
  final String phone;
  final String vehicle;
  final DriverSource source;

  /// '' unless [source] is saved.
  final String savedId;
}
