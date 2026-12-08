/// Writing a board press, and the saved drivers (design 3.9.2, 3.9.4).
///
/// Every press is ONE Firestore transaction: read the booking fresh, let
/// [planOps] decide, write, and append one timeline entry naming the
/// line. The transaction body never throws (M1): on the web a Dart error
/// thrown there reaches the caller as an anonymous JavaScript error, so
/// the body returns a [TxOutcome] and a refusal is raised as
/// [OpsConflict] only after `runTransaction` has returned.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/firebase/firebase_bootstrap.dart';
import '../../../data/models/booking_crm.dart';
import '../admin_providers.dart';
import '../booking_line_merge.dart';
import 'ops_model.dart';
import 'ops_plan.dart';
import 'ops_time.dart';

/// What the boards write through. Both methods throw AFTER the
/// transaction: [OpsConflict] for a refusal in plain words, or the
/// body's own error with its own stack.
abstract interface class OpsWriter {
  Future<void> run(OpsCommand cmd);
  Future<void> editDrivers(DriversEdit edit);
}

/// The real writer.
class FirestoreOpsWriter implements OpsWriter {
  FirestoreOpsWriter(this._db, this._actor);

  final FirebaseFirestore _db;
  final OpsActor _actor;

  @override
  Future<void> run(OpsCommand cmd) async {
    final ref = _db.collection('confirmedBookings').doc(cmd.number);
    final outcome = await _db.runTransaction<TxOutcome>((tx) async {
      try {
        final snap = await tx.get(ref);
        if (!snap.exists) {
          return TxRefused(
              'Booking ${cmd.number} no longer exists. Nothing was saved.');
        }
        final fresh = ConfirmedBooking.fromMap(snap.id, snap.data()!);
        final OpsPlan plan;
        switch (planOps(fresh, cmd,
            actor: _actor, now: DateTime.now().toUtc())) {
          case Refused(:final message):
            return TxRefused(message);
          case Planned(plan: final p):
            plan = p;
        }
        final next = plan.nextBooking;
        if (next == null) {
          // Ops-only: field paths, so nothing else on the document is
          // touched and updatedAt does not move (L1). A FieldPath, never
          // a dotted string, so an odd line id cannot be misread.
          tx.update(ref, <Object, Object?>{
            for (final e in plan.opsSet.entries)
              FieldPath(['ops', plan.cid, e.key]): e.value,
            for (final k in plan.opsDelete)
              FieldPath(['ops', plan.cid, k]): FieldValue.delete(),
            if (plan.historyEntry != null)
              FieldPath(['ops', plan.cid, 'history']):
                  FieldValue.arrayUnion([plan.historyEntry]),
            if (plan.noteEntry != null)
              FieldPath(['ops', plan.cid, 'notes']):
                  FieldValue.arrayUnion([plan.noteEntry]),
          });
        } else {
          // Line press (L2): today's save() write, from the FRESH
          // booking, plus the ops leaves merged in the same write (C6).
          // updatedAt is the press moment itself, so a later Undo cancel
          // can tell whether anything saved the booking since (data C2).
          tx.set(
              ref,
              <String, Object?>{
                ...next.toMap(),
                'updatedAt': plan.atIso,
                'ops': {
                  plan.cid: <String, Object?>{
                    ...plan.opsSet,
                    for (final k in plan.opsDelete) k: FieldValue.delete(),
                    if (plan.historyEntry != null)
                      'history': FieldValue.arrayUnion([plan.historyEntry]),
                  },
                },
              },
              SetOptions(merge: true));
        }
        tx.set(ref.collection('timeline').doc(), plan.timeline);
        return const TxWritten();
      } catch (e, st) {
        // Returned, so it never crosses the JavaScript boundary (M1).
        return TxFailed(e, st);
      }
    });
    switch (outcome) {
      case TxWritten():
        return;
      case TxRefused(:final message):
        throw OpsConflict(message);
      case TxFailed(:final error, :final stack):
        Error.throwWithStackTrace(error, stack);
    }
  }

  @override
  Future<void> editDrivers(DriversEdit edit) async {
    final ref = _db.collection('settings').doc('transportDrivers');
    final outcome = await _db.runTransaction<TxOutcome>((tx) async {
      try {
        final snap = await tx.get(ref);
        final list = SavedDriver.listFrom(snap.data());
        switch (applyDriversEdit(list, edit)) {
          case DriversRefused(:final message):
            return TxRefused(message);
          case DriversNext(:final drivers):
            tx.set(ref, {
              'drivers': [for (final d in drivers) d.toMap()],
              'updatedAt': DateTime.now().toUtc().toIso8601String(),
              'updatedBy': _actor.email,
            });
            return const TxWritten();
        }
      } catch (e, st) {
        return TxFailed(e, st);
      }
    });
    switch (outcome) {
      case TxWritten():
        return;
      case TxRefused(:final message):
        throw OpsConflict(message);
      case TxFailed(:final error, :final stack):
        Error.throwWithStackTrace(error, stack);
    }
  }
}

/// The writer when there is no Firebase app (tests, misconfiguration).
class OfflineOpsWriter implements OpsWriter {
  const OfflineOpsWriter();

  @override
  Future<void> run(OpsCommand cmd) =>
      Future.error(StateError('The console is not connected.'));

  @override
  Future<void> editDrivers(DriversEdit edit) =>
      Future.error(StateError('The console is not connected.'));
}

/// One change to the saved drivers list (owners only).
sealed class DriversEdit {}

/// Adds a driver; its id is assigned by [applyDriversEdit].
final class AddDriver extends DriversEdit {
  AddDriver(this.driver);
  final SavedDriver driver;
}

/// Replaces the driver with the same id.
final class UpdateDriver extends DriversEdit {
  UpdateDriver(this.driver);
  final SavedDriver driver;
}

final class SetDriverActive extends DriversEdit {
  SetDriverActive(this.id, this.active);
  final String id;
  final bool active;
}

final class DeleteDriver extends DriversEdit {
  DeleteDriver(this.id);
  final String id;
}

/// What [applyDriversEdit] decided.
sealed class DriversResult {}

final class DriversNext extends DriversResult {
  DriversNext(this.drivers);
  final List<SavedDriver> drivers;
}

final class DriversRefused extends DriversResult {
  DriversRefused(this.message);
  final String message;
}

final _phoneCharacters = RegExp(r'^[0-9+\-() ]+$');

String _newDriverId() =>
    'd_${DateTime.now().toUtc().microsecondsSinceEpoch.toRadixString(36)}';

/// The saved drivers after [edit], or a refusal in plain words (3.9.4).
/// Pure and never throws: it runs inside a transaction body. [newId]
/// mints the id of an added driver (`d_` + base 36 of the creation
/// microseconds by default).
DriversResult applyDriversEdit(List<SavedDriver> list, DriversEdit edit,
    {String Function()? newId}) {
  final gone = DriversRefused('This driver was changed by someone else. '
      'Close the list and open it again.');

  DriversRefused? invalid(SavedDriver d) {
    final name = d.name.trim();
    if (name.length < 2 || name.length > 60) {
      return DriversRefused("Write the driver's name.");
    }
    final phone = d.phone.trim();
    if (!hasDriverPhone(phone) || !_phoneCharacters.hasMatch(phone)) {
      return DriversRefused('Write a phone number with at least 7 digits.');
    }
    return null;
  }

  SavedDriver clean(SavedDriver d, String id) {
    final vehicle = d.vehicle.trim();
    return SavedDriver(
      id: id,
      name: d.name.trim(),
      phone: d.phone.trim(),
      vehicle: vehicle.length <= 60 ? vehicle : vehicle.substring(0, 60),
      active: d.active,
    );
  }

  bool duplicate(SavedDriver d, {String exceptId = ''}) => list.any((x) =>
      x.id != exceptId &&
      normName(x.name) == normName(d.name) &&
      phoneDigits(x.phone) == phoneDigits(d.phone));

  const dupMessage = 'A driver with this name and phone is already saved.';

  switch (edit) {
    case AddDriver(:final driver):
      final bad = invalid(driver);
      if (bad != null) return bad;
      if (duplicate(driver)) return DriversRefused(dupMessage);
      var id = (newId ?? _newDriverId)();
      while (id.isEmpty || list.any((x) => x.id == id)) {
        id = '${id.isEmpty ? 'd_' : id}x';
      }
      return DriversNext([...list, clean(driver, id)]);
    case UpdateDriver(:final driver):
      final i = list.indexWhere((x) => x.id == driver.id);
      if (i < 0) return gone;
      final bad = invalid(driver);
      if (bad != null) return bad;
      if (duplicate(driver, exceptId: driver.id)) {
        return DriversRefused(dupMessage);
      }
      return DriversNext([...list]..[i] = clean(driver, driver.id));
    case SetDriverActive(:final id, :final active):
      final i = list.indexWhere((x) => x.id == id);
      if (i < 0) return gone;
      return DriversNext([...list]..[i] = list[i].copyWith(active: active));
    case DeleteDriver(:final id):
      final i = list.indexWhere((x) => x.id == id);
      if (i < 0) return gone;
      return DriversNext([...list]..removeAt(i));
  }
}

/// The writer for this login: Firestore when connected and signed in,
/// otherwise one that refuses every write.
final opsWriterProvider = Provider<OpsWriter>((ref) {
  final me = ref.watch(staffSelfProvider).value;
  if (!FirebaseBootstrap.initialized || me == null) {
    return const OfflineOpsWriter();
  }
  return FirestoreOpsWriter(FirebaseFirestore.instance, OpsActor(me.email, me.name));
});
