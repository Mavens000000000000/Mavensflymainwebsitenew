/// Every board press, decided by one pure function (design 3.9.1).
///
/// [planOps] reads the FRESH booking inside the press's transaction,
/// checks that the card's state is still true (2.6), and returns the
/// exact writes: the `ops.<cid>` leaves to set and delete, the history
/// or note entry to append, the booking to write for a line press (L2),
/// and the timeline entry (1.5). It never throws, because it runs inside
/// a transaction body: every failed precondition is a [Refused] with the
/// plain words staff read.
///
/// The transition tables of sections 2.2 and 2.4 are its specification.
/// A line press changes the line itself (the driver, Cancelled) and never
/// sets `ops.status`; it removes one only when that step was marked on
/// another day, because its own stamp of the day would otherwise bring
/// the old step back (L2). An ops-only press never returns a booking. The
/// only supplier statuses a plan writes are `cancelled` and, on Undo
/// cancel, one of the four values the history says the line had before.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../../data/models/booking_crm.dart';
import '../booking_repo.dart' show rederiveBooking;
import 'ops_model.dart';
import 'ops_time.dart';
import 'stay_logic.dart';
import 'trip_logic.dart';

/// What a press does.
enum OpsAction {
  tripAdvance,
  tripBack,
  tripNoShow,
  assignDriver,
  changeDriver,
  cancelLine,
  undoCancel,
  stayCheckIn,
  stayCheckOut,
  stayNoShow,
  stayLeftEarly,
  stayUndo,
  addNote,
}

/// One press, carrying the state the screen showed.
@immutable
class OpsCommand {
  const OpsCommand({
    required this.number,
    required this.cid,
    required this.action,
    this.expected = '',
    this.expectedDriver = '',
    this.reason = '',
    this.leftOn,
    this.driver,
    this.noteHeadline = '',
    this.noteText = '',
  });

  /// The booking number, which is the document id.
  final String number;

  /// The line id.
  final String cid;
  final OpsAction action;

  /// The TripStep.id or StayStep.id the screen showed.
  final String expected;

  /// The driverKey the screen showed: `<normName(name)>|<phone digits>`.
  final String expectedDriver;

  /// Required where section 2 says so.
  final String reason;

  /// stayLeftEarly only.
  final OpsDay? leftOn;

  /// assignDriver and changeDriver only.
  final DriverChoice? driver;

  /// addNote only.
  final String noteHeadline, noteText;
}

/// The writes of one press.
@immutable
class OpsPlan {
  const OpsPlan({
    required this.number,
    required this.cid,
    this.nextBooking,
    this.opsSet = const {},
    this.opsDelete = const {},
    this.historyEntry,
    this.noteEntry,
    required this.timeline,
    required this.atIso,
    required this.successText,
  });

  final String number, cid;

  /// Non-null for a line press (L2): the whole booking, written with
  /// merge as `save()` writes it.
  final ConfirmedBooking? nextBooking;

  /// `ops.<cid>.<leaf> = value`, strings only.
  final Map<String, Object> opsSet;

  /// `ops.<cid>.<leaf>` removed.
  final Set<String> opsDelete;

  /// Appended to `ops.<cid>.history`.
  final Map<String, Object>? historyEntry;

  /// Appended to `ops.<cid>.notes`.
  final Map<String, Object>? noteEntry;

  /// `{what, detail, by, at, componentId}`.
  final Map<String, Object> timeline;

  /// The press moment: statusAt, the history entry's at, and (line
  /// presses) the booking's updatedAt.
  final String atIso;

  /// The snackbar.
  final String successText;
}

/// What [planOps] decided.
sealed class PlanResult {
  const PlanResult();
}

final class Planned extends PlanResult {
  const Planned(this.plan);
  final OpsPlan plan;
}

final class Refused extends PlanResult {
  const Refused(this.message);
  final String message;
}

/// The supplier status Undo cancel may put back: one of the four values
/// a line can return to, never cancelled or declined, never an unknown
/// word from the history.
ComponentStatus? _restorableStatus(String id) => switch (id) {
      'draft' => ComponentStatus.draft,
      'requested' => ComponentStatus.requested,
      'confirmed' => ComponentStatus.confirmed,
      'waitlisted' => ComponentStatus.waitlisted,
      _ => null,
    };

/// The ONLY way this file changes a line's service fields: the driver's
/// name and phone, set together, or removed together when both are null.
Map<String, dynamic> _withDriver(Map<String, dynamic> fields,
    {String? name, String? phone}) {
  final next = {...fields}
    ..remove('driverName')
    ..remove('driverContact');
  if (name == null || phone == null) return next;
  return {...next, 'driverName': name, 'driverContact': phone};
}

const _reasonRefusal = Refused('Write a short reason first.');

/// Decides one press against the FRESH booking (design 3.9.1). Pure;
/// never throws.
PlanResult planOps(ConfirmedBooking fresh, OpsCommand cmd,
    {required OpsActor actor, required DateTime now}) {
  BookingComponent? line;
  for (final c in fresh.components) {
    if (c.id == cmd.cid) {
      line = c;
      break;
    }
  }
  final missing = Refused('This service is no longer on booking '
      '${fresh.number}. Nothing was saved.');
  if (line == null) return missing;
  if (cmd.action != OpsAction.addNote &&
      fresh.stage == BookingStage.cancelled) {
    return const Refused('This booking was cancelled. Nothing was saved.');
  }
  final isTrip = line.kind == 'transport';
  final isStay = line.kind == 'hotel';
  final tripOnly = const {
    OpsAction.tripAdvance,
    OpsAction.tripBack,
    OpsAction.tripNoShow,
    OpsAction.assignDriver,
    OpsAction.changeDriver,
  }.contains(cmd.action);
  final stayOnly = const {
    OpsAction.stayCheckIn,
    OpsAction.stayCheckOut,
    OpsAction.stayNoShow,
    OpsAction.stayLeftEarly,
    OpsAction.stayUndo,
  }.contains(cmd.action);
  if ((!isTrip && !isStay) || (tripOnly && !isTrip) || (stayOnly && !isStay)) {
    return missing;
  }
  // Milliseconds, as the web writes them: `2026-12-08T11:15:02.120Z`.
  final at = DateTime.fromMillisecondsSinceEpoch(
      now.toUtc().millisecondsSinceEpoch,
      isUtc: true);
  final ctx = _Ctx(fresh, line, actor, at);
  return isTrip ? _planTrip(ctx, cmd) : _planStay(ctx, cmd);
}

/// What every branch of a plan needs.
class _Ctx {
  _Ctx(this.fresh, this.line, this.actor, this.now)
      : iso = now.toIso8601String(),
        ops = LineOps.of(fresh, line.id);

  final ConfirmedBooking fresh;
  final BookingComponent line;
  final OpsActor actor;
  final DateTime now;
  final String iso;
  final LineOps ops;

  String get cid => line.id;

  /// Who and when, and the line's day (C14), for every state-changing
  /// press.
  Map<String, Object> stamp(OpsDay? day) => {
        'statusAt': iso,
        'statusBy': actor.email,
        'statusByName': actor.name,
        if (day != null) 'day': day.iso,
      };

  /// What a line press that stamps [day] also removes (L2, C14): a step
  /// marked on another day, ignored until now, which the new stamp would
  /// otherwise bring back; for a stay with the moments that went with it.
  /// The stored value is read as the server reads it ([LineOps.statusText],
  /// L4): a string the board does not know goes too, and a value that is
  /// not a string is ignored on both sides, so it stays. A press that sets
  /// its own status overwrites the old one instead.
  Set<String> staleStep(OpsDay? day) {
    if (day == null || ops.statusText.isEmpty || ops.markedOn(day)) {
      return const {};
    }
    return {
      'status',
      if (line.kind == 'hotel') ...const [
        'checkedInAt',
        'checkedOutAt',
        'leftOn',
      ],
    };
  }

  Map<String, Object> history(String action, String from, String to,
      [Map<String, String> extra = const {}]) =>
      {
        'action': action,
        'from': from,
        'to': to,
        'at': iso,
        'by': actor.email,
        'byName': actor.name,
        for (final e in extra.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      };

  Map<String, Object> timeline(String what, List<String> parts) => {
        'what': what,
        'detail': parts.where((p) => p.isNotEmpty).join(' · '),
        'by': actor.email,
        'at': iso,
        'componentId': cid,
      };

  /// The booking with [next] in place of the line, re-derived as `save()`
  /// does (roll-ups, due dates).
  ConfirmedBooking withLine(BookingComponent next) => rederiveBooking(
      fresh.copyWith(components: [
        for (final c in fresh.components) c.id == next.id ? next : c,
      ]),
      now: now);

  /// ` — Sana K. · 14:12` when the board made the line's current state.
  String changedBy(String stepId, OpsZone zone) {
    final last = ops.lastChange;
    final when = last?.at;
    if (last == null || when == null || last.to != stepId) return '';
    return ' — ${shortName(last.byName, last.by)} · '
        '${stampWhen(when, now, zone)}';
  }

  OpsPlan plan({
    ConfirmedBooking? nextBooking,
    Map<String, Object> opsSet = const {},
    Set<String> opsDelete = const {},
    Map<String, Object>? historyEntry,
    Map<String, Object>? noteEntry,
    required Map<String, Object> timeline,
    required String successText,
  }) =>
      OpsPlan(
        number: fresh.number,
        cid: cid,
        nextBooking: nextBooking,
        opsSet: opsSet,
        opsDelete: opsDelete,
        historyEntry: historyEntry,
        noteEntry: noteEntry,
        timeline: timeline,
        atIso: iso,
        successText: successText,
      );
}

/// A reason of 3-140 characters, trimmed; null when it is not one.
String? _reason(String raw) {
  final r = raw.trim();
  return r.length < 3 || r.length > 140 ? null : r;
}

String _clip(String s, int n) => s.length <= n ? s : s.substring(0, n);

/// The note entry, or the refusal for an empty headline.
PlanResult _note(_Ctx c, OpsCommand cmd, String noun) {
  final headline = _clip(cmd.noteHeadline.trim(), 80);
  if (headline.isEmpty) return const Refused('Write a headline first.');
  final text = _clip(cmd.noteText.trim(), 300);
  return Planned(c.plan(
    noteEntry: {
      'at': c.iso,
      'by': c.actor.email,
      'byName': c.actor.name,
      'headline': headline,
      if (text.isNotEmpty) 'text': text,
    },
    timeline: c.timeline('$noun ${c.cid} › Note',
        [text.isEmpty ? headline : '$headline — $text']),
    successText: 'Note added',
  ));
}

/// Cancel (T14, H4): the line's own status, with the supplier status it
/// had kept in the history for Undo cancel. `ops.status` stays as it was,
/// unless it was marked on another day (L2).
PlanResult _cancel(_Ctx c, OpsCommand cmd, String noun, String fromStep,
    OpsDay? day) {
  final reason = _reason(cmd.reason);
  if (reason == null) return _reasonRefusal;
  final next = c.line.copyWith(status: ComponentStatus.cancelled);
  return Planned(c.plan(
    nextBooking: c.withLine(next),
    opsSet: {'reason': reason, ...c.stamp(day)},
    opsDelete: c.staleStep(day),
    historyEntry: c.history('cancel', fromStep, 'cancelled', {
      'reason': reason,
      'prevLineStatus': c.line.status.id,
    }),
    timeline: c.timeline('$noun ${c.cid} › Cancelled', [
      'Reason: $reason',
      'Was ${c.line.status.label} with the supplier',
    ]),
    successText: noun == 'Trip' ? 'Trip cancelled' : 'Stay cancelled',
  ));
}

/// Undo cancel (T15, H10): only for a cancel the board made, while
/// nothing has saved the booking since (data C2).
PlanResult _undoCancel(_Ctx c, OpsCommand cmd, String noun, OpsDay? day,
    String Function(BookingComponent restoredLine) stepAfter) {
  final reason = _reason(cmd.reason);
  if (reason == null) return _reasonRefusal;
  final onBooking = Refused('This ${noun.toLowerCase()} was cancelled on the '
      'booking itself, so the board cannot tell what it was before. Change '
      'it on the booking.');
  final entry = c.ops.latestAction('cancel');
  final entryAt = entry?.at;
  if (entry == null || entryAt == null) return onBooking;
  final updated = c.fresh.updatedAt;
  if (updated == null || !updated.isAtSameMomentAs(entryAt)) {
    return const Refused('The booking was changed after this cancel, so the '
        'board cannot undo it safely. Change it on the booking.');
  }
  final restored = _restorableStatus(entry.prevLineStatus);
  if (restored == null) return onBooking;
  final next = c.line.copyWith(status: restored);
  return Planned(c.plan(
    nextBooking: c.withLine(next),
    opsSet: c.stamp(day),
    opsDelete: {'reason', ...c.staleStep(day)},
    historyEntry: c.history('undoCancel', 'cancelled', stepAfter(next), {
      'reason': reason,
      'restoredLineStatus': restored.id,
    }),
    timeline: c.timeline('$noun ${c.cid} › Cancel undone', [
      'Back to ${restored.label}',
      'Reason: $reason',
    ]),
    successText: 'Cancel undone',
  ));
}

String _routeText(TripView t) {
  if (t.from.isEmpty && t.to.isEmpty) return t.route;
  return '${t.from.isEmpty ? '—' : t.from} › ${t.to.isEmpty ? '—' : t.to}';
}

String _dayClock(TripView t) {
  final d = t.day;
  if (d == null) return '';
  final date = shortDate(d, weekday: false);
  return t.clock == null ? date : '$date ${t.clock}';
}

/// The step a trip falls back to when `ops.status` is removed.
TripStep _fallback(TripView t) =>
    t.driverName.isNotEmpty || hasDriverPhone(t.driverPhone)
        ? TripStep.driverAssigned
        : TripStep.requested;

/// A driver choice that passes the dialogs' own rules, or the refusal.
/// The same two predicates choose the drivers the Assign dialog offers
/// (`driverOptions`), so an offered driver is never refused.
({DriverChoice? choice, Refused? refused}) _validDriver(DriverChoice? d) {
  const noPhone = Refused('Write a phone number with at least 7 digits.');
  if (d == null) return (choice: null, refused: noPhone);
  final name = d.name.trim();
  if (!isDriverName(name)) {
    return (choice: null, refused: const Refused("Write the driver's name."));
  }
  final phone = d.phone.trim();
  if (!hasDriverPhone(phone)) return (choice: null, refused: noPhone);
  return (
    choice: DriverChoice(
      name: name,
      phone: phone,
      vehicle: _clip(d.vehicle.trim(), 60),
      source: d.source,
      savedId: d.savedId,
    ),
    refused: null,
  );
}

PlanResult _planTrip(_Ctx c, OpsCommand cmd) {
  final t = tripViewOf(c.fresh, c.line);
  final day = t.day;
  if (cmd.action == OpsAction.addNote) return _note(c, cmd, 'Trip');
  final changed = Refused('This trip changed while you were looking. It is '
      'now ${t.step.label}${c.changedBy(t.step.id, OpsZone.sa)}. Nothing was '
      'saved.');
  if (t.step.id != cmd.expected) return changed;
  final driverNow = t.driverName.isNotEmpty
      ? t.driverName
      : hasDriverPhone(t.driverPhone)
          ? t.driverPhone
          : 'no driver';
  final driverChanged = Refused('The driver on this trip changed while you '
      'were looking. It is now $driverNow. Nothing was saved.');
  final route = _routeText(t);
  final dayClock = _dayClock(t);
  final what = 'Trip ${c.cid} ›';

  switch (cmd.action) {
    case OpsAction.assignDriver:
      if (t.step != TripStep.requested) return changed;
      final v = _validDriver(cmd.driver);
      final d = v.choice;
      if (d == null) return v.refused!;
      final next = c.line
          .copyWith(fields: _withDriver(c.line.fields, name: d.name, phone: d.phone));
      return Planned(c.plan(
        nextBooking: c.withLine(next),
        opsSet: c.stamp(day),
        opsDelete: {'reason', ...c.staleStep(day)},
        historyEntry: {
          ...c.history('assignDriver', t.step.id, TripStep.driverAssigned.id, {
            'driverName': d.name,
            'driverContact': d.phone,
            'driverVehicle': d.vehicle,
          }),
          'prevDriverName': t.driverName,
          'prevDriverContact': t.driverPhone,
        },
        timeline: c.timeline('$what Driver assigned',
            [d.name, d.phone, route, dayClock]),
        successText: 'Driver assigned · ${d.name}',
      ));

    case OpsAction.changeDriver:
      if (t.step != TripStep.driverAssigned && t.step != TripStep.onTheWay) {
        return changed;
      }
      if (t.driverKey != cmd.expectedDriver) return driverChanged;
      final v = _validDriver(cmd.driver);
      final d = v.choice;
      if (d == null) return v.refused!;
      if (driverKey(d.name, d.phone) == t.driverKey) {
        return const Refused('That driver is already on this trip.');
      }
      final next = c.line
          .copyWith(fields: _withDriver(c.line.fields, name: d.name, phone: d.phone));
      final nameOnly = t.driverPhoneOnly;
      return Planned(c.plan(
        nextBooking: c.withLine(next),
        opsSet: c.stamp(day),
        opsDelete: {'reason', ...c.staleStep(day)},
        historyEntry: {
          ...c.history('changeDriver', t.step.id, t.step.id, {
            'driverName': d.name,
            'driverContact': d.phone,
            'driverVehicle': d.vehicle,
          }),
          'prevDriverName': t.driverName,
          'prevDriverContact': t.driverPhone,
        },
        timeline: c.timeline('$what Driver changed', [
          t.driverName.isEmpty ? d.name : '${d.name} (was ${t.driverName})',
          d.phone,
          route,
          dayClock,
        ]),
        successText: nameOnly
            ? 'Driver name saved · ${d.name}'
            : 'Driver changed · ${d.name}',
      ));

    case OpsAction.tripAdvance:
      final to = switch (t.step) {
        TripStep.driverAssigned => TripStep.onTheWay,
        TripStep.onTheWay => TripStep.pickedUp,
        TripStep.pickedUp => TripStep.dropped,
        TripStep.dropped => TripStep.completed,
        _ => null,
      };
      if (to == null) return changed;
      return Planned(c.plan(
        opsSet: {'status': to.id, ...c.stamp(day)},
        opsDelete: const {'reason'},
        historyEntry: c.history('advance', t.step.id, to.id),
        timeline: c.timeline('$what ${to.label}', [route, dayClock]),
        successText:
            'Marked ${to.label.toLowerCase()} · ${clockOf(c.now, OpsZone.sa.offsetHours)}',
      ));

    case OpsAction.tripBack:
      final reason = _reason(cmd.reason);
      switch (t.step) {
        case TripStep.driverAssigned:
          // T3: Remove driver. The trip goes back to Requested.
          if (t.driverKey != cmd.expectedDriver) return driverChanged;
          if (reason == null) return _reasonRefusal;
          final next =
              c.line.copyWith(fields: _withDriver(c.line.fields));
          return Planned(c.plan(
            nextBooking: c.withLine(next),
            opsSet: c.stamp(day),
            opsDelete: {'reason', ...c.staleStep(day)},
            historyEntry: {
              ...c.history('unassignDriver', t.step.id,
                  TripStep.requested.id, {'reason': reason}),
              'prevDriverName': t.driverName,
              'prevDriverContact': t.driverPhone,
            },
            timeline: c.timeline('$what Back to Requested', [
              'Driver ${t.driverName.isEmpty ? t.driverPhone : t.driverName} '
                  'removed',
              'Reason: $reason',
            ]),
            successText: 'Driver removed',
          ));
        case TripStep.onTheWay ||
              TripStep.pickedUp ||
              TripStep.dropped ||
              TripStep.completed:
          if (reason == null) return _reasonRefusal;
          // T8-T11: one step back; Driver assigned is derived again.
          final to = switch (t.step) {
            TripStep.pickedUp => TripStep.onTheWay,
            TripStep.dropped => TripStep.pickedUp,
            TripStep.completed => TripStep.dropped,
            _ => _fallback(t),
          };
          final derived = to == TripStep.driverAssigned ||
              to == TripStep.requested;
          return Planned(c.plan(
            opsSet: {if (!derived) 'status': to.id, ...c.stamp(day)},
            opsDelete: {if (derived) 'status', 'reason'},
            historyEntry:
                c.history('back', t.step.id, to.id, {'reason': reason}),
            timeline:
                c.timeline('$what Back to ${to.label}', ['Reason: $reason']),
            successText: 'Moved back to ${to.label}',
          ));
        case TripStep.noShow:
          // T13: Undo no-show, back to the step it was marked from.
          if (reason == null) return _reasonRefusal;
          final marked = c.ops.latestTo(TripStep.noShow.id);
          final to = marked?.from == TripStep.onTheWay.id
              ? TripStep.onTheWay
              : _fallback(t);
          final keep = to == TripStep.onTheWay;
          return Planned(c.plan(
            opsSet: {if (keep) 'status': to.id, ...c.stamp(day)},
            opsDelete: {if (!keep) 'status', 'reason'},
            historyEntry:
                c.history('undo', t.step.id, to.id, {'reason': reason}),
            timeline: c.timeline('$what No-show undone',
                ['Back to ${to.label}', 'Reason: $reason']),
            successText: 'No-show undone',
          ));
        default:
          return changed;
      }

    case OpsAction.tripNoShow:
      if (t.step != TripStep.driverAssigned && t.step != TripStep.onTheWay) {
        return changed;
      }
      final reason = _reason(cmd.reason);
      if (reason == null) return _reasonRefusal;
      return Planned(c.plan(
        opsSet: {'status': TripStep.noShow.id, 'reason': reason, ...c.stamp(day)},
        historyEntry: c.history(
            'noShow', t.step.id, TripStep.noShow.id, {'reason': reason}),
        timeline: c.timeline('$what No-show', ['Reason: $reason']),
        successText: 'Marked no-show',
      ));

    case OpsAction.cancelLine:
      if (t.step != TripStep.requested &&
          t.step != TripStep.driverAssigned &&
          t.step != TripStep.onTheWay) {
        return changed;
      }
      return _cancel(c, cmd, 'Trip', t.step.id, day);

    case OpsAction.undoCancel:
      if (t.step != TripStep.cancelled) return changed;
      return _undoCancel(c, cmd, 'Trip', day,
          (next) => deriveTripStep(c.fresh, next, c.ops).id);

    default:
      return changed;
  }
}

PlanResult _planStay(_Ctx c, OpsCommand cmd) {
  final step = deriveStayStep(c.fresh, c.line, c.ops);
  final days = stayDays(c.line);
  final checkIn = days.checkIn;
  if (cmd.action == OpsAction.addNote) return _note(c, cmd, 'Stay');
  final changed = Refused('This stay changed while you were looking. It is '
      'now ${step.label}${c.changedBy(step.id, OpsZone.pk)}. Nothing was '
      'saved.');
  // C8: Reserved and Confirmed are one starting state for Mark checked
  // in, No-show and Cancel stay.
  final family = cmd.action == OpsAction.stayCheckIn ||
      cmd.action == OpsAction.stayNoShow ||
      cmd.action == OpsAction.cancelLine;
  if (family) {
    final shown = StayStep.byId(cmd.expected);
    if (shown == null || !shown.notMarked || !step.notMarked) return changed;
  } else if (step.id != cmd.expected) {
    return changed;
  }
  if (checkIn == null) return changed;
  final todayPk = pakistanToday(c.now);
  final what = 'Stay ${c.cid} ›';
  final hotel = (c.line.fields['hotelName'] ?? '').toString().trim();
  final place = [
    hotel.isNotEmpty ? hotel : c.line.supplierName.trim(),
    (c.line.fields['city'] ?? '').toString().trim(),
  ].where((s) => s.isNotEmpty).join(', ');
  final guest = c.fresh.customerName.trim();
  // Where an undo of a first mark lands: the supplier status decides.
  final notMarked = c.line.status == ComponentStatus.confirmed
      ? StayStep.confirmed.id
      : StayStep.reserved.id;

  switch (cmd.action) {
    case OpsAction.stayCheckIn:
      if (checkIn > todayPk) {
        return Refused('Check-in can be marked from ${shortDate(checkIn)}. '
            'Nothing was saved.');
      }
      return Planned(c.plan(
        opsSet: {
          'status': StayStep.checkedIn.id,
          'checkedInAt': c.iso,
          ...c.stamp(checkIn),
        },
        opsDelete: const {'reason', 'checkedOutAt', 'leftOn'},
        historyEntry: c.history('checkIn', step.id, StayStep.checkedIn.id),
        timeline: c.timeline('$what Checked in', [place, guest]),
        successText:
            'Checked in · ${clockOf(c.now, OpsZone.pk.offsetHours)}',
      ));

    case OpsAction.stayCheckOut:
      if (step != StayStep.checkedIn) return changed;
      return Planned(c.plan(
        opsSet: {
          'status': StayStep.checkedOut.id,
          'checkedOutAt': c.iso,
          ...c.stamp(checkIn),
        },
        opsDelete: const {'reason'},
        historyEntry: c.history('checkOut', step.id, StayStep.checkedOut.id),
        timeline: c.timeline('$what Checked out', [place, guest]),
        successText:
            'Checked out · ${clockOf(c.now, OpsZone.pk.offsetHours)}',
      ));

    case OpsAction.stayNoShow:
      if (checkIn > todayPk) {
        return Refused('Check-in can be marked from ${shortDate(checkIn)}. '
            'Nothing was saved.');
      }
      final reason = _reason(cmd.reason);
      if (reason == null) return _reasonRefusal;
      return Planned(c.plan(
        opsSet: {
          'status': StayStep.noShow.id,
          'reason': reason,
          ...c.stamp(checkIn),
        },
        historyEntry: c.history(
            'noShow', step.id, StayStep.noShow.id, {'reason': reason}),
        timeline: c.timeline('$what No-show', ['Reason: $reason']),
        successText: 'Marked no-show',
      ));

    case OpsAction.cancelLine:
      return _cancel(c, cmd, 'Stay', step.id, checkIn);

    case OpsAction.stayLeftEarly:
      if (step != StayStep.checkedIn) return changed;
      final reason = _reason(cmd.reason);
      if (reason == null) return _reasonRefusal;
      final out = days.checkOut;
      final beforeOut = out?.addDays(-1);
      final last =
          beforeOut != null && beforeOut < todayPk ? beforeOut : todayPk;
      final leftOn = cmd.leftOn;
      if (leftOn == null || leftOn < checkIn || leftOn > last) {
        return Refused('Choose a leaving date from ${shortDate(checkIn)} to '
            '${shortDate(last)}. Nothing was saved.');
      }
      return Planned(c.plan(
        opsSet: {
          'status': StayStep.leftEarly.id,
          'leftOn': leftOn.iso,
          'reason': reason,
          ...c.stamp(checkIn),
        },
        historyEntry: c.history('leftEarly', step.id, StayStep.leftEarly.id,
            {'reason': reason, 'leftOn': leftOn.iso}),
        timeline: c.timeline('$what Left early', [
          'Left on ${shortDate(leftOn, weekday: false)}',
          'Reason: $reason',
        ]),
        successText: 'Marked left early',
      ));

    case OpsAction.stayUndo:
      final reason = _reason(cmd.reason);
      if (reason == null) return _reasonRefusal;
      final history = {'reason': reason};
      switch (step) {
        case StayStep.checkedIn:
          final to = notMarked;
          return Planned(c.plan(
            opsSet: c.stamp(checkIn),
            opsDelete: const {'status', 'checkedInAt', 'reason'},
            historyEntry: c.history('undo', step.id, to, history),
            timeline:
                c.timeline('$what Check-in undone', ['Reason: $reason']),
            successText: 'Check-in undone',
          ));
        case StayStep.checkedOut:
          return Planned(c.plan(
            opsSet: {'status': StayStep.checkedIn.id, ...c.stamp(checkIn)},
            opsDelete: const {'checkedOutAt', 'reason'},
            historyEntry:
                c.history('undo', step.id, StayStep.checkedIn.id, history),
            timeline:
                c.timeline('$what Check-out undone', ['Reason: $reason']),
            successText: 'Check-out undone',
          ));
        case StayStep.noShow:
          final to = notMarked;
          return Planned(c.plan(
            opsSet: c.stamp(checkIn),
            opsDelete: const {'status', 'reason'},
            historyEntry: c.history('undo', step.id, to, history),
            timeline:
                c.timeline('$what No-show undone', ['Reason: $reason']),
            successText: 'No-show undone',
          ));
        case StayStep.leftEarly:
          return Planned(c.plan(
            opsSet: {'status': StayStep.checkedIn.id, ...c.stamp(checkIn)},
            opsDelete: const {'leftOn', 'reason'},
            historyEntry:
                c.history('undo', step.id, StayStep.checkedIn.id, history),
            timeline:
                c.timeline('$what Left early undone', ['Reason: $reason']),
            successText: 'Left early undone',
          ));
        default:
          return changed;
      }

    case OpsAction.undoCancel:
      if (step != StayStep.cancelled) return changed;
      return _undoCancel(c, cmd, 'Stay', checkIn,
          (next) => deriveStayStep(c.fresh, next, c.ops).id);

    default:
      return changed;
  }
}

/// The only way the board builds a trip press, so a card and its dialog
/// cannot disagree. [driver] is for assignDriver and changeDriver;
/// [headline] and [text] for addNote.
OpsCommand tripCommand(TripView t, TripAction a,
        {String reason = '',
        DriverChoice? driver,
        String headline = '',
        String text = ''}) =>
    OpsCommand(
      number: t.booking.number,
      cid: t.line.id,
      action: switch (a) {
        TripAction.assignDriver => OpsAction.assignDriver,
        TripAction.changeDriver => OpsAction.changeDriver,
        TripAction.markOnTheWay ||
        TripAction.markPickedUp ||
        TripAction.markDropped ||
        TripAction.markCompleted =>
          OpsAction.tripAdvance,
        TripAction.removeDriver ||
        TripAction.backToDriverAssigned ||
        TripAction.backToOnTheWay ||
        TripAction.backToPickedUp ||
        TripAction.backToDropped ||
        TripAction.undoNoShow =>
          OpsAction.tripBack,
        TripAction.noShow => OpsAction.tripNoShow,
        TripAction.cancel => OpsAction.cancelLine,
        TripAction.undoCancel => OpsAction.undoCancel,
        TripAction.addNote => OpsAction.addNote,
      },
      expected: t.step.id,
      expectedDriver: t.driverKey,
      reason: reason,
      driver: driver,
      noteHeadline: headline,
      noteText: text,
    );

/// The only way the board builds a stay press.
OpsCommand stayCommand(StayView s, StayAction a,
        {String reason = '',
        OpsDay? leftOn,
        String headline = '',
        String text = ''}) =>
    OpsCommand(
      number: s.booking.number,
      cid: s.line.id,
      action: switch (a) {
        StayAction.checkIn => OpsAction.stayCheckIn,
        StayAction.checkOut => OpsAction.stayCheckOut,
        StayAction.noShow => OpsAction.stayNoShow,
        StayAction.cancel => OpsAction.cancelLine,
        StayAction.leftEarly => OpsAction.stayLeftEarly,
        StayAction.undoCheckIn ||
        StayAction.undoCheckOut ||
        StayAction.undoNoShow ||
        StayAction.undoLeftEarly =>
          OpsAction.stayUndo,
        StayAction.undoCancel => OpsAction.undoCancel,
        StayAction.addNote => OpsAction.addNote,
      },
      expected: s.step.id,
      reason: reason,
      leftOn: leftOn,
      noteHeadline: headline,
      noteText: text,
    );
