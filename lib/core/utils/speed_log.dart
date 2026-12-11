/// How long the console's saves and prints take, so a slow one is seen
/// instead of guessed at.
library;

import 'dart:convert';

import '../storage/local_store_stub.dart'
    if (dart.library.js_interop) '../storage/local_store_web.dart';

class SpeedEntry {
  const SpeedEntry(this.what, this.ms, this.at, {this.ok = true});
  final String what;
  final int ms;
  final DateTime at;
  final bool ok;

  Map<String, dynamic> toJson() =>
      {'w': what, 'ms': ms, 'at': at.millisecondsSinceEpoch, 'ok': ok};

  static SpeedEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final what = j['w'], ms = j['ms'], at = j['at'];
    if (what is! String || ms is! int || at is! int) return null;
    return SpeedEntry(what, ms, DateTime.fromMillisecondsSinceEpoch(at),
        ok: j['ok'] != false);
  }
}

/// An action this long is reported to the company log, not only kept
/// on this browser.
const kSlowMs = 5000;
const _key = 'mf_speed_log_v1';
const _keep = 150;

List<SpeedEntry>? _entries;

/// Called for every action that took [kSlowMs] or longer. The console
/// points it at the activity log; it must never throw.
void Function(SpeedEntry entry)? onSlowAction;

/// The timings kept on this browser, newest first.
List<SpeedEntry> speedEntries() {
  if (_entries == null) {
    final out = <SpeedEntry>[];
    try {
      final raw = json.decode(readLocal(_key) ?? '[]');
      if (raw is List) {
        for (final j in raw) {
          final e = SpeedEntry.fromJson(j);
          if (e != null) out.add(e);
        }
      }
    } catch (_) {}
    _entries = out;
  }
  return List.unmodifiable(_entries!);
}

void clearSpeedEntries() {
  _entries = [];
  try {
    writeLocal(_key, '[]');
  } catch (_) {}
}

void recordSpeed(SpeedEntry e) {
  speedEntries();
  _entries!.insert(0, e);
  if (_entries!.length > _keep) _entries!.removeRange(_keep, _entries!.length);
  try {
    writeLocal(_key, json.encode([for (final x in _entries!) x.toJson()]));
  } catch (_) {}
  if (e.ms >= kSlowMs) {
    try {
      onSlowAction?.call(e);
    } catch (_) {}
  }
}

/// Runs [run] and records how long it took under the name [what]. The
/// result and any error pass through untouched.
Future<T> timed<T>(String what, Future<T> Function() run) async {
  final clock = Stopwatch()..start();
  var ok = false;
  try {
    final r = await run();
    ok = true;
    return r;
  } finally {
    recordSpeed(
        SpeedEntry(what, clock.elapsedMilliseconds, DateTime.now(), ok: ok));
  }
}

/// Per action: how many, the average, the slowest; slowest average
/// first.
List<({String what, int count, int avgMs, int maxMs, int slow})> speedSummary(
    List<SpeedEntry> entries) {
  final by = <String, List<int>>{};
  for (final e in entries) {
    (by[e.what] ??= []).add(e.ms);
  }
  final out = [
    for (final e in by.entries)
      (
        what: e.key,
        count: e.value.length,
        avgMs: (e.value.reduce((a, b) => a + b) / e.value.length).round(),
        maxMs: e.value.reduce((a, b) => a > b ? a : b),
        slow: e.value.where((m) => m >= kSlowMs).length,
      ),
  ];
  return out..sort((a, b) => b.avgMs.compareTo(a.avgMs));
}

String speedLabel(int ms) =>
    ms < 1000 ? '$ms ms' : '${(ms / 1000).toStringAsFixed(1)} s';
