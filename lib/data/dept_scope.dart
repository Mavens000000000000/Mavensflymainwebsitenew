/// Which records a login may ask the database for.
///
/// The server refuses a department login that asks for every booking,
/// invoice or activity entry (firestore.rules, "Department walls"), so
/// the console asks only for the department's own and the login's own,
/// as separate equality queries joined here. Equality-only queries need
/// no composite index.
library;

import 'dart:async';

import 'models/cms_models.dart';
import 'models/permissions.dart';

/// [all]: the owner, a System Admin and Accounts read every department.
typedef ViewScope = ({bool all, String dept, String email});

ViewScope? viewScopeOf(StaffMember? me) => me == null
    ? null
    : (
        all: me.department == Department.superAdmin ||
            me.role == StaffRole.systemAdmin.id ||
            me.department == Department.accounts,
        dept: me.department.id,
        email: me.email,
      );

/// The hotel and transport desks arrange services for every department's
/// travellers, so they read every confirmed booking.
bool readsEveryBooking(ViewScope scope) =>
    scope.all || scope.dept == 'hotels' || scope.dept == 'transport';

/// Joins live lists into one without duplicates, once every part has
/// answered; [sort] orders the result.
Stream<List<T>> joinLive<T>(
  List<Stream<List<T>>> parts, {
  required String Function(T) id,
  required int Function(T, T) sort,
}) {
  final latest = List<List<T>?>.filled(parts.length, null);
  final subs = <StreamSubscription<List<T>>>[];
  late final StreamController<List<T>> out;
  void emit() {
    if (latest.any((l) => l == null)) return;
    final byId = <String, T>{};
    for (final list in latest) {
      for (final item in list!) {
        byId[id(item)] = item;
      }
    }
    out.add(byId.values.toList()..sort(sort));
  }

  out = StreamController<List<T>>(
    onListen: () {
      for (var i = 0; i < parts.length; i++) {
        subs.add(parts[i].listen((list) {
          latest[i] = list;
          emit();
        }, onError: out.addError));
      }
    },
    onCancel: () async {
      for (final s in subs) {
        await s.cancel();
      }
    },
  );
  return out.stream;
}

/// [preferred], or [fallback] when [preferred] fails before it has
/// answered. A department's leads are asked for newest-first, which
/// needs a composite index; indexes are deployed by hand, so until one
/// is there the same question is asked unordered: slower, never an
/// outage.
Stream<T> orElseLive<T>(Stream<T> preferred, Stream<T> Function() fallback) {
  StreamSubscription<T>? sub;
  var answered = false;
  var fellBack = false;
  late final StreamController<T> out;
  out = StreamController<T>(
    onListen: () {
      sub = preferred.listen((v) {
        answered = true;
        out.add(v);
      }, onError: (Object e, StackTrace st) {
        if (answered || fellBack) {
          out.addError(e, st);
          return;
        }
        fellBack = true;
        sub?.cancel();
        sub = fallback().listen(out.add, onError: out.addError);
      });
    },
    onCancel: () => sub?.cancel(),
  );
  return out.stream;
}

/// The day an activity entry belongs to, as its `day` field: lets a
/// department read today's and yesterday's entries without an index.
String activityDay(DateTime at) => at.toUtc().toIso8601String().substring(0, 10);
