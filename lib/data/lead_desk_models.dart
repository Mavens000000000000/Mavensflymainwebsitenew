/// What the server's lead desk answers. Examples of every answer stand in
/// test/fixtures/leaddesk/, read by the server's rig and by this file's test.
library;

import 'lead_fields.dart';
import 'lead_rules.dart';

Map<String, dynamic> _m(Object? v) =>
    v is Map ? {for (final e in v.entries) '${e.key}': e.value} : const {};
List<dynamic> _l(Object? v) => v is List ? v : const [];
String _s(Object? v) => v == null ? '' : '$v'.trim();
int _i(Object? v) => v is num ? v.toInt() : 0;
int? _n(Object? v) => v is num ? v.toInt() : null;
DateTime? _t(Object? v) => DateTime.tryParse(_s(v))?.toLocal();
List<String> _ss(Object? v) => [for (final x in _l(v)) _s(x)];

// ── GET /admin/leads/desk ───────────────────────────────────────────────

/// One colleague on the board and in every window that gives leads.
class DeskPerson {
  DeskPerson(Map<String, dynamic> m)
    : email = _s(m['email']).toLowerCase(),
      name = _s(m['name']),
      department = _s(m['department']),
      manager = m['manager'] == true,
      enabled = m['enabled'] == true,
      worksInquiries = _m(m['works'])['inquiries'] == true,
      worksBookings = _m(m['works'])['bookings'] == true,
      services = _ss(m['services']),
      awayUntil = _t(_m(m['away'])['until']),
      open = _i(m['open']),
      notCalled = _i(m['notCalled']),
      notCalledSince = _t(m['notCalledSince']),
      followUpsToday = _i(m['followUpsToday']),
      followUpsLate = _i(m['followUpsLate']),
      givenToday = _i(m['givenToday']),
      monthGiven = _i(_m(m['month'])['given']),
      monthBooked = _i(_m(m['month'])['booked']),
      monthFirstCall = _n(_m(m['month'])['firstCall']);

  final String email, name, department;
  final bool manager, enabled, worksInquiries, worksBookings;
  final List<String> services; // of the sentences; empty: on no list
  final DateTime? awayUntil; // null: here
  final int open, notCalled, followUpsToday, followUpsLate, givenToday;
  final DateTime? notCalledSince;
  final int monthGiven, monthBooked;
  final int? monthFirstCall; // working minutes; null: nothing to measure

  bool get here => enabled && awayUntil == null;
  bool works(String collection) =>
      collection == 'bookings' ? worksBookings : worksInquiries;
}

/// Why a line stands under "Waiting for you", in the order of the page.
enum DeskLineKind {
  late, // [who] has not called; [since], [passAt]
  off, // [who] cannot sign in any more; [late] follow-ups
  department, // [who] works in [department] now
  nobody, // nobody on the list of [service] is here
  noList, // no sentence fits [service]
  tried, // two people had it and did not call
  free, // nobody has taken it, [since]
  away, // [who] is away [until]; [cannotWait]
  imported, // an old list, [name], [since] when it came
}

class DeskLine {
  DeskLine(Map<String, dynamic> m)
    : kind = DeskLineKind.values.byName(_s(m['kind'])),
      n = _i(m['n']),
      leads = _ss(m['leads']),
      cannotWait = _ss(m['cannotWait']),
      who = _s(m['who']),
      service = _s(m['service']),
      department = _s(m['department']),
      name = _s(m['name']),
      late = _i(m['late']),
      since = _t(m['since'] ?? m['at']),
      passAt = _t(m['passAt']),
      until = _t(m['until']);

  final DeskLineKind kind;
  final int n;

  /// `collection/id`, in the order they are dealt out.
  final List<String> leads, cannotWait;
  final String who, service, department, name;
  final int late;
  final DateTime? since, passAt, until;

  /// The leads of this line for the give window, or some of them.
  List<LeadSeen> seenOf(List<String> paths) => [
    for (final p in paths)
      (collection: p.split('/').first, id: p.split('/').last, seen: who),
  ];
}

/// "If one came now": [to] and why him, or [wait] when nobody can take it.
typedef DeskNext = ({String to, String how, String wait});

class LeadDesk {
  LeadDesk(Map<String, dynamic> m)
    : at = _t(m['at']) ?? DateTime.now(),
      mayChange = m['mayChange'] == true,
      rules = LeadRules.fromMap(_m(m['rules'])),
      open = _m(m['rules'])['open'] == true,
      opensAt = _t(_m(m['rules'])['opensAt']),
      people = [for (final p in _l(m['people'])) DeskPerson(_m(p))],
      cannot = [
        for (final p in _l(m['cannot']))
          (name: _s(_m(p)['name']), department: _s(_m(p)['department'])),
      ],
      waiting = [
        // A newer server may know a line this page does not.
        for (final w in _l(m['waiting']))
          if (DeskLineKind.values.asNameMap().containsKey(_s(_m(w)['kind'])))
            DeskLine(_m(w)),
      ],
      next = {
        for (final e in _m(m['next']).entries)
          e.key: (
            to: _s(_m(e.value)['to']),
            how: _s(_m(e.value)['how']),
            wait: _s(_m(e.value)['wait']),
          ),
      },
      free = _i(_m(m['free'])['now']),
      imported = _i(_m(m['free'])['imported']);

  final DateTime at;
  final bool mayChange; // the sentences, not the leads
  final LeadRules rules;
  final bool open;
  final DateTime? opensAt;
  final List<DeskPerson> people;
  final List<({String name, String department})> cannot;
  final List<DeskLine> waiting;
  final Map<String, DeskNext> next; // by service, '*' for all other
  final int free, imported;

  DeskPerson? person(String email) =>
      people.where((p) => p.email == email.toLowerCase()).firstOrNull;

  /// Who gets a lead of [service] next, '' when nobody is here.
  String nextFor(String service) => (next[service] ?? next['*'])?.to ?? '';
}

// ── POST /admin/leads/desk/give ─────────────────────────────────────────

/// One lead and who gets it; [to] '' puts it back under Available.
typedef LeadGift = ({String collection, String id, String seen, String to});

class GiveResult {
  const GiveResult(this.given, this.left);
  final List<String> given; // ids
  final List<({String id, String code, String why})> left;

  GiveResult operator +(GiveResult o) =>
      GiveResult([...given, ...o.given], [...left, ...o.left]);

  factory GiveResult.fromMap(Map<String, dynamic> m) =>
      GiveResult(_ss(m['given']), [
        for (final x in _l(m['left']))
          (id: _s(_m(x)['id']), code: _s(_m(x)['code']), why: _s(_m(x)['why'])),
      ]);
}

/// Shares [n] leads among [loads] (open leads of each person, in the order of
/// the screen): the same number each, the odd ones to whoever has the fewest
/// open, or [counts] when somebody changed the numbers. Answers the place of
/// the person for every lead, one each in turn. The same function as `dealOut`
/// of functions/lead-rules.js (deal.json).
List<int> dealOut(int n, List<int> loads, {List<int>? counts}) {
  if (loads.isEmpty) return const [];
  final left = counts == null
      ? List.filled(loads.length, n ~/ loads.length)
      : [...counts];
  if (counts == null) {
    final order = [for (var i = 0; i < loads.length; i++) i]
      ..sort((a, b) {
        final c = loads[a].compareTo(loads[b]);
        return c != 0 ? c : a.compareTo(b);
      });
    for (var k = 0; k < n % loads.length; k++) {
      left[order[k]]++;
    }
  }
  final out = <int>[];
  for (var k = 0; out.length < n && left.any((x) => x > 0); k++) {
    final i = k % loads.length;
    if (left[i] > 0) {
      left[i]--;
      out.add(i);
    }
  }
  return out;
}

// ── GET /admin/leads/desk/figures ───────────────────────────────────────

/// One row of Performance. given = booked + open + lost + closed + passedOn +
/// movedAway, always.
class FigureRow {
  FigureRow(Map<String, dynamic> m)
    : key = _s(m['key']),
      name = _s(m['name']),
      given = _i(m['given']),
      claimed = _i(m['claimed']),
      called = _i(m['called']),
      firstCall = _n(m['firstCall']),
      average = _n(m['average']),
      inTime = _i(m['inTime']),
      timed = _i(m['timed']),
      booked = _i(m['booked']),
      open = _i(m['open']),
      lost = _i(m['lost']),
      closed = _i(m['closed']),
      passedOn = _i(m['passedOn']),
      movedAway = _i(m['movedAway']),
      rate = _n(m['rate']),
      followUps = _i(m['followUps']);

  final String key, name;
  final int given, claimed, called, inTime, timed, followUps;
  final int booked, open, lost, closed, passedOn, movedAway;
  final int? firstCall, average, rate; // null: nothing can be said
}

class LeadFigures {
  LeadFigures(Map<String, dynamic> m)
    : rows = [for (final r in _l(m['rows'])) FigureRow(_m(r))],
      came = _i(_m(m['company'])['came']),
      cameBefore = _i(_m(m['company'])['cameBefore']),
      nobody = _i(_m(m['company'])['nobody']),
      booked = _i(_m(m['company'])['booked']),
      neverCalled = _i(_m(m['company'])['neverCalled']),
      firstCall = _n(_m(m['company'])['firstCall']),
      lostWhy = _named(m['lost']),
      bookedFrom = _named(m['booked']);

  final List<FigureRow> rows;
  final int came, cameBefore, nobody, booked, neverCalled;
  final int? firstCall;
  final List<({String name, int n})> lostWhy, bookedFrom;

  static List<({String name, int n})> _named(Object? v) => [
    for (final x in _l(v)) (name: _s(_m(x)['name']), n: _i(_m(x)['n'])),
  ];
}
