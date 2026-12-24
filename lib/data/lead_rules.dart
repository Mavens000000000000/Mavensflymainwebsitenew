/// The CEO's sentences: who gets a new lead, when, and until when it wants a
/// call (settings/leadAssign). The server reads the same document with
/// functions/lead-rules.js; test/fixtures/leaddesk/rules.json holds documents
/// and what both make of them.
library;

import 'lead_fields.dart';

Map<String, dynamic> _m(Object? v) =>
    v is Map ? {for (final e in v.entries) '${e.key}': e.value} : const {};
List<dynamic> _l(Object? v) => v is List ? v : const [];
String _s(Object? v) => v == null ? '' : '$v'.trim();
DateTime? _t(Object? v) => DateTime.tryParse(_s(v))?.toLocal();
List<String> _ss(Object? v) => [for (final x in _l(v)) _s(x)];

/// One limit: its own switch and its working minutes.
class LeadLimit {
  const LeadLimit(this.on, this.minutes);
  final bool on;
  final int minutes;
}

/// "Hotel leads go to Ayesha, Hamza · in turn".
class LeadSentence {
  const LeadSentence(this.services, this.people, {this.fewest = false});
  final List<String> services; // '*' is "All other leads"
  final List<String> people;
  final bool fewest;

  Map<String, Object> toMap() => {
    'services': services,
    'people': people,
    'how': fewest ? 'fewest' : 'turn',
  };
}

/// Working days and hours in Lahore (UTC+5 all year). Minutes of the day;
/// 20:00 to 02:00 runs past midnight.
class LeadHours {
  const LeadHours({
    this.days = const [1, 2, 3, 4, 5, 6],
    this.from = 600,
    this.to = 1140,
    this.closed = const [],
  });
  final List<int> days; // 1 is Monday
  final int from;
  final int to;
  final List<String> closed; // '2027-03-20'

  static const _lahore = Duration(hours: 5);
  static const _day = Duration(days: 1);

  /// Midnight in Lahore of the day of [t].
  static DateTime _start(DateTime t) {
    final l = t.toUtc().add(_lahore);
    return DateTime.utc(l.year, l.month, l.day).subtract(_lahore);
  }

  /// The open hours that begin on the day of [t]; null on a closed day.
  (DateTime, DateTime)? _span(DateTime t) {
    final start = _start(t);
    final l = start.add(_lahore);
    if (!days.contains(l.weekday) ||
        closed.contains(l.toIso8601String().substring(0, 10))) {
      return null;
    }
    final end = to > from ? to : to + 1440;
    return (
      start.add(Duration(minutes: from)),
      start.add(Duration(minutes: end)),
    );
  }

  (DateTime, DateTime)? _spanFrom(DateTime t) {
    for (var k = -1; k < 32; k++) {
      final s = _span(t.add(_day * k));
      if (s != null && t.isBefore(s.$2)) return s;
    }
    return null;
  }

  bool isOpen(DateTime t) {
    final s = _spanFrom(t);
    return s != null && !t.isBefore(s.$1);
  }

  /// [t] itself while the office is open, else the next opening.
  DateTime? opening(DateTime t) {
    final s = _spanFrom(t);
    if (s == null) return null;
    return (t.isBefore(s.$1) ? s.$1 : t).toLocal();
  }

  /// Does the office open on the day of [t]? For "Tomorrow", "Monday".
  bool worksOn(DateTime t) => _span(t) != null;
}

class LeadRules {
  const LeadRules({
    this.on = false,
    this.since,
    this.known = true,
    this.sentences = const [],
    this.hours = const LeadHours(),
    this.first = const LeadLimit(false, 30),
    this.tell = const LeadLimit(false, 60),
    this.pass = const LeadLimit(false, 120),
    this.waiting = const LeadLimit(false, 20),
    this.tellWho = const [],
    this.passToNext = true,
    this.updatedAt = '',
  });

  final bool on;
  final DateTime? since;

  /// "A customer who wrote before goes back to the person who had them".
  final bool known;
  final List<LeadSentence> sentences;
  final LeadHours hours;
  final LeadLimit first, tell, pass, waiting;
  final List<String> tellWho; // empty: every lead manager
  final bool passToNext; // else back under Available

  /// Sent back with a save: somebody else's save meanwhile is refused.
  final String updatedAt;

  /// "Call before 11:00 AM" is only said while a limit is on.
  bool get hasLimit => first.on || tell.on || goesOn;

  /// "Next person at …": handing on is giving out, it stops with [on].
  bool get goesOn => pass.on && on;

  /// The same reading as `readRules` of functions/lead-rules.js: whatever is
  /// missing or odd is off, or the plain value.
  factory LeadRules.fromMap(Map<String, dynamic>? doc) {
    final d = doc ?? const <String, dynamic>{};
    int clock(Object? v, int or) {
      final x = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(_s(v));
      return x == null ? or : int.parse(x[1]!) * 60 + int.parse(x[2]!);
    }

    int minutes(Object? v, int or) =>
        v is num && v >= 5 && v <= 2880 ? v.round() : or;
    LeadLimit limit(String key, int or, [int least = 0]) {
      final x = _m(d[key]);
      final m = minutes(x['minutes'], or);
      return LeadLimit(x['on'] == true, m < least ? least : m);
    }

    final seen = <String>{};
    final sentences = <LeadSentence>[];
    for (final r in _l(d['rules'])) {
      final x = _m(r);
      final services = [
        for (final s in _ss(x['services']))
          if ((s == '*' || (s != 'sales' && kLeadServices.containsKey(s))) &&
              seen.add(s))
            s,
      ];
      if (services.isEmpty) continue;
      sentences.add(
        LeadSentence(services, [
          ...{
            for (final p in _ss(x['people']))
              if (p.isNotEmpty) p.toLowerCase(),
          },
        ], fewest: x['how'] == 'fewest'),
      );
    }
    final h = _m(d['hours']);
    final days = [
      for (final v in _l(h['days']))
        if (v is num && v >= 1 && v <= 7) v.toInt(),
    ];
    final first = limit('first', 30);
    return LeadRules(
      on: d['on'] == true,
      since: _t(d['since']),
      known: d['known'] != false,
      sentences: sentences,
      hours: LeadHours(
        days: days.isEmpty ? const [1, 2, 3, 4, 5, 6] : days,
        from: clock(h['from'], 600),
        to: clock(h['to'], 1140),
        closed: _ss(h['closed']),
      ),
      first: first,
      tell: limit('tell', 60, first.minutes),
      pass: limit('pass', 120, first.minutes),
      waiting: limit('waiting', 20),
      tellWho: [for (final p in _ss(_m(d['tell'])['who'])) p.toLowerCase()],
      passToNext: _m(d['pass'])['to'] != 'available',
      updatedAt: _s(d['updatedAt']),
    );
  }
}
