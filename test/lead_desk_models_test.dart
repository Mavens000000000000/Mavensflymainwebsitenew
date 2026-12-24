import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/lead_desk_models.dart';
import 'package:mavensfly/data/lead_rules.dart';

dynamic _read(String name) =>
    json.decode(File('test/fixtures/leaddesk/$name.json').readAsStringSync());

void main() {
  test('dealing out: the same answer as the server', () {
    for (final c in _read('deal') as List) {
      final people = [for (final p in c['people'] as List) p as Map];
      final gets = dealOut(c['n'] as int, [
        for (final p in people) p['load'] as int,
      ], counts: (c['counts'] as List?)?.cast<int>());
      expect([for (final i in gets) people[i]['email']], c['gets']);
    }
  });

  test('the sentences: the same reading as the server', () {
    for (final c in _read('rules') as List) {
      final r = LeadRules.fromMap((c['doc'] as Map?)?.cast<String, dynamic>());
      final want = c['reads'] as Map;
      expect(r.on, want['on'], reason: '${c['doc']}');
      expect(r.known, want['known']);
      expect([
        for (final s in r.sentences)
          {
            'services': s.services,
            'how': s.fewest ? 'fewest' : 'turn',
            'people': s.people,
          },
      ], want['rules']);
      expect(r.hours.days, want['hours']['days']);
      expect(r.hours.from, want['hours']['from']);
      expect(r.hours.to, want['hours']['to']);
      expect(r.hours.closed, want['hours']['closed']);
      for (final (limit, key) in [
        (r.first, 'first'),
        (r.tell, 'tell'),
        (r.pass, 'pass'),
        (r.waiting, 'waiting'),
      ]) {
        expect(limit.minutes, want[key]['minutes'], reason: '$key ${c['doc']}');
        if (key != 'pass') expect(limit.on, want[key]['on'], reason: key);
      }
      expect(r.goesOn, want['pass']['on']);
      expect(r.passToNext, want['pass']['to'] == 'next');
      expect(r.tellWho, want['tell']['who']);
    }
  });

  test('hours: closed on Sunday and after seven, open on Monday at ten', () {
    const h = LeadHours();
    DateTime at(String s) => DateTime.parse('$s:00+05:00');
    expect(h.isOpen(at('2026-12-28T09:59')), isFalse);
    expect(h.isOpen(at('2026-12-28T10:00')), isTrue);
    expect(h.isOpen(at('2026-12-28T19:00')), isFalse);
    expect(
      h
          .opening(at('2026-12-26T21:10'))!
          .isAtSameMomentAs(at('2026-12-28T10:00')),
      isTrue,
    );
    const late = LeadHours(from: 1200, to: 120);
    expect(late.isOpen(at('2026-12-29T01:30')), isTrue);
    expect(late.isOpen(at('2026-12-28T01:50')), isFalse);
  });

  test('the board', () {
    final d = LeadDesk((_read('desk') as Map).cast<String, dynamic>());
    expect(d.waiting.map((w) => w.kind.name), [
      'late', 'off', 'department', 'noList', 'free', 'away', 'imported', //
    ]);
    expect(d.person('nadia')!.here, isFalse);
    expect(d.person('zubair')!.enabled, isFalse);
    expect(d.nextFor('hotels'), 'ayesha');
    expect(d.cannot.map((c) => c.name), ['Hamza Ali', 'Rida']);
    final away = d.waiting.singleWhere((w) => w.kind == DeskLineKind.away);
    expect(away.seenOf(away.cannotWait), [
      (collection: 'inquiries', id: 'n1', seen: 'nadia'),
      (collection: 'inquiries', id: 'n3', seen: 'nadia'),
    ]);
  });

  test('the figures: every row adds up', () {
    final f = LeadFigures((_read('figures') as Map).cast<String, dynamic>());
    expect(f.rows, isNotEmpty);
    for (final r in f.rows) {
      expect(
        r.booked + r.open + r.lost + r.closed + r.passedOn + r.movedAway,
        r.given,
        reason: r.name,
      );
    }
  });
}
