// The board writer the widget tests use (design 4.4).
//
// It keeps "what Firestore would hold" in memory and runs the REAL
// planOps on it, so a widget test exercises the real rules: an ops-only
// plan sets and deletes leaves and appends to history or notes, a line
// plan merges the booking the way set(merge: true) does (maps merged
// leaf by leaf, arrays replaced) with updatedAt = the press moment, and
// every plan appends its timeline entry. A refusal is thrown as
// OpsConflict, exactly as the real writer does after its transaction.
//
// What it cannot show is the web's boxing of an error thrown inside a
// transaction body (M1): the source guard of design 6.4 item 13 and the
// end-to-end run cover that.
import 'dart:async';

import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_repo.dart' show rederiveBooking;
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_plan.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';

DateTime _utcNow() => DateTime.now().toUtc();

class FakeOpsWriter implements OpsWriter {
  FakeOpsWriter(
    List<ConfirmedBooking> bookings, {
    this.actor = const OpsActor('tester@example.test', 'Test User'),
    DateTime Function()? clock,
  }) : _clock = clock ?? _utcNow {
    for (final b in bookings) {
      _docs[b.number] = rawOf(b);
    }
  }

  final OpsActor actor;
  final DateTime Function() _clock;

  /// Every command [run] received, refused ones included.
  final List<OpsCommand> commands = [];

  /// Every edit [editDrivers] received.
  final List<DriversEdit> driverEdits = [];

  /// The saved drivers, as `settings/transportDrivers` would hold them.
  List<SavedDriver> drivers = [];

  /// Thrown once by the next call: an OpsConflict, or an error whose text
  /// holds `permission-denied`.
  Object? failNext;

  final _docs = <String, Map<String, dynamic>>{};
  final _timelines = <String, List<Map<String, Object>>>{};
  final _bookingChanges = StreamController<List<ConfirmedBooking>>.broadcast();
  final _driverChanges = StreamController<List<SavedDriver>>.broadcast();
  var _nextDriver = 0;

  /// The bookings as the console would parse them now.
  List<ConfirmedBooking> get current => [
        for (final e in _docs.entries)
          ConfirmedBooking.fromMap(e.key, _copy(e.value) as Map<String, dynamic>),
      ];

  /// Feed `confirmedBookingsProvider` with it: the current list on
  /// listen, then every change.
  Stream<List<ConfirmedBooking>> get bookings =>
      _replay(() => current, _bookingChanges.stream);

  /// Feed `transportDriversProvider` with it.
  Stream<List<SavedDriver>> get savedDrivers =>
      _replay(() => drivers, _driverChanges.stream);

  /// What Firestore would hold for booking [number], for assertions.
  Map<String, dynamic> rawDoc(String number) =>
      _copy(_docs[number]) as Map<String, dynamic>;

  /// The timeline entries appended to booking [number], oldest first.
  List<Map<String, Object>> timeline(String number) =>
      List.unmodifiable(_timelines[number] ?? const []);

  @override
  Future<void> run(OpsCommand cmd) async {
    commands.add(cmd);
    final fail = failNext;
    if (fail != null) {
      failNext = null;
      throw fail;
    }
    final raw = _docs[cmd.number];
    if (raw == null) {
      throw OpsConflict(
          'Booking ${cmd.number} no longer exists. Nothing was saved.');
    }
    final fresh = ConfirmedBooking.fromMap(
        cmd.number, _copy(raw) as Map<String, dynamic>);
    switch (planOps(fresh, cmd, actor: actor, now: _clock())) {
      case Refused(:final message):
        throw OpsConflict(message);
      case Planned(:final plan):
        _apply(raw, plan);
        (_timelines[cmd.number] ??= []).add(plan.timeline);
    }
    _bookingChanges.add(current);
  }

  @override
  Future<void> editDrivers(DriversEdit edit) async {
    driverEdits.add(edit);
    final fail = failNext;
    if (fail != null) {
      failNext = null;
      throw fail;
    }
    switch (applyDriversEdit(drivers, edit,
        newId: () => 'd_test${++_nextDriver}')) {
      case DriversRefused(:final message):
        throw OpsConflict(message);
      case DriversNext(drivers: final next):
        drivers = next;
    }
    _driverChanges.add(drivers);
  }

  /// Puts [line] in the place of the line with its id, as a save of the
  /// booking form does: the roll-ups follow, the board state stays.
  void replaceLine(String number, BookingComponent line) {
    final b = current.firstWhere((b) => b.number == number);
    _docs[number] = rawOf(rederiveBooking(
        b.copyWith(components: [
          for (final c in b.components) c.id == line.id ? line : c,
        ]),
        now: _clock()));
    _bookingChanges.add(current);
  }

  /// The document a booking is stored as: `toMap()` plus the maps it never
  /// writes (`ops`, `vouchers`, what the server keeps beside the services of
  /// an invoice), with its own `updatedAt`.
  static Map<String, dynamic> rawOf(ConfirmedBooking b) {
    final m = Map<String, dynamic>.from(_copy(b.toMap()) as Map);
    final updated = b.updatedAt;
    if (updated == null) {
      m.remove('updatedAt');
    } else {
      m['updatedAt'] = updated.toUtc().toIso8601String();
    }
    if (b.ops.isNotEmpty) m['ops'] = _copy(b.ops);
    if (b.vouchers.isNotEmpty) m['vouchers'] = _copy(b.vouchers);
    if (b.invoiceStays.isNotEmpty) m['invoiceStays'] = _copy(b.invoiceStays);
    if (b.invoiceTransfers.isNotEmpty) {
      m['invoiceTransfers'] = _copy(b.invoiceTransfers);
    }
    return m;
  }

  void _apply(Map<String, dynamic> raw, OpsPlan plan) {
    final next = plan.nextBooking;
    if (next != null) {
      _merge(raw, {...next.toMap(), 'updatedAt': plan.atIso});
    }
    final opsRaw = raw['ops'];
    final ops = opsRaw is Map<String, dynamic> ? opsRaw : <String, dynamic>{};
    raw['ops'] = ops;
    final lineRaw = ops[plan.cid];
    final line =
        lineRaw is Map<String, dynamic> ? lineRaw : <String, dynamic>{};
    ops[plan.cid] = line;
    for (final e in plan.opsSet.entries) {
      line[e.key] = e.value;
    }
    for (final k in plan.opsDelete) {
      line.remove(k);
    }
    final history = plan.historyEntry;
    if (history != null) _arrayUnion(line, 'history', history);
    final note = plan.noteEntry;
    if (note != null) _arrayUnion(line, 'notes', note);
  }

  /// set(merge: true): nested maps merged leaf by leaf, everything else
  /// (arrays included) replaced.
  static void _merge(Map<String, dynamic> into, Map<String, dynamic> from) {
    for (final e in from.entries) {
      final old = into[e.key];
      final v = e.value;
      if (v is Map && old is Map<String, dynamic>) {
        _merge(old, Map<String, dynamic>.from(v));
      } else {
        into[e.key] = _copy(v);
      }
    }
  }

  static void _arrayUnion(
      Map<String, dynamic> into, String key, Map<String, Object> item) {
    final raw = into[key];
    final list = raw is List ? raw : <dynamic>[];
    into[key] = list;
    final copy = _copy(item);
    if (!list.any((x) => _same(x, copy))) list.add(copy);
  }

  static bool _same(Object? a, Object? b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final k in a.keys) {
        if (!b.containsKey(k) || !_same(a[k], b[k])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_same(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  static Object? _copy(Object? v) {
    if (v is Map) {
      return <String, dynamic>{
        for (final e in v.entries) '${e.key}': _copy(e.value),
      };
    }
    if (v is List) return [for (final x in v) _copy(x)];
    return v;
  }

  static Stream<T> _replay<T>(T Function() now, Stream<T> changes) {
    late StreamController<T> c;
    StreamSubscription<T>? sub;
    c = StreamController<T>(
      onListen: () {
        c.add(now());
        sub = changes.listen(c.add);
      },
      onCancel: () => sub?.cancel(),
    );
    return c.stream;
  }
}
