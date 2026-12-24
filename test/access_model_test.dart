/// "What can Sana open?" without a screen: the cards, the presses, the
/// numbers, the words, the way back and the menu.
///
/// fixtures/access-expected.json is the design's own table: 112 people, what
/// was pressed for each, and everything the page and the record say then.
/// Where the console decided otherwise after it was written, [_asDecided]
/// says so, line by line; nothing else may differ.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/access_model.dart';
import 'package:mavensfly/data/models/access_options.dart';
import 'package:mavensfly/data/models/access_record.dart';
import 'package:mavensfly/data/models/permissions.dart';

import 'support/access_people.dart';

typedef _Json = Map<String, dynamic>;

/// The design's case with what was decided after it.
_Json _asDecided(_Json c) {
  final given = c['given'] as List;
  final desk = given.contains('desk');
  final record = c['record'] as _Json?;
  final manager = record?['role'] == 'systemAdmin';
  // 1. The two totals over the invoices are Accounts' alone (23 Dec, 22:20
  //    UTC): nobody else has them with his department.
  if (!desk) (record?['perms'] as Map?)?.remove('invoices.totals');
  for (final door in (c['menu'] as _Json)['doors'] as List) {
    final entries = (door as _Json)['entries'] as List;
    // 3. "Import names" gets its screen, and its line in the menu, with the
    //    next release. Until then there is only today's "Import & Posting":
    //    the Manager's, behind his own door, and now also of whoever posts
    //    service sheets without the Accounts desk (that one posts from the
    //    Posting Center).
    final imports = manager ? door['door'] == 'Admin' : !desk;
    door['entries'] = [
      for (final e in entries.cast<_Json>())
        if (switch (e['label']) {
          // 2. "Journal Entry" left the menu with the finance options.
          'Journal Entry' => false,
          'Import names' => manager && imports,
          'Import & Posting' => imports,
          _ => true,
        })
          if (e['label'] == 'Import names')
            {...e, 'label': 'Import & Posting'}
          else
            e,
    ];
  }
  return c;
}

void main() {
  group('The design\'s table', () {
    final cases =
        (jsonDecode(
                  File('test/fixtures/access-expected.json').readAsStringSync(),
                )
                as _Json)['cases']
            as List;

    for (final raw in cases.cast<_Json>()) {
      final presses = (raw['presses'] as List).join(', ');
      test('${raw['name']}${presses.isEmpty ? '' : ': $presses'}', () {
        final want = _asDecided(raw);
        final p = pressed(presses).person;

        expect([for (final o in p.held.keys) o.id]..sort(), want['given']);
        for (final card in AccessCard.values) {
          final s = p.cardOf(card);
          expect(
            {
              'says': s.word,
              'switches': [for (final o in s.switches) o.id],
              'extra': [for (final o in s.extras) o.id],
              'already': [
                for (final (from, options) in s.already)
                  {
                    'from': from.name,
                    'options': [for (final o in options) o.id],
                  },
              ],
              'line': p.closedNote(card),
            },
            (want['cards'] as Map)[card.name],
            reason: card.title,
          );
        }
        expect(p.diff.isUsual, want['usual']);
        expect([
          for (var level = 0; level < 4; level++) plainWords(p.sentence(level)),
        ], want['sentence']);
        if (!p.opensSomething) {
          expect(previewOf(p).doors, isEmpty);
          expect(want['record'], isNull);
          return;
        }
        expect(p.notGiven, want['notGiven']);

        // Headings and lines; their order is the one of today's menu, see
        // access_record_test.dart.
        final menu = previewOf(p);
        final doors = (want['menu'] as _Json)['doors'] as List;
        expect(
          [for (final d in menu.doors) d.door.title],
          [for (final d in doors) d['door']],
        );
        final labels = <String>{};
        for (final (i, d) in menu.doors.indexed) {
          final lines = {
            for (final e in (doors[i]['entries'] as List).cast<_Json>())
              '${e['under']} | ${e['label']}': (e['inside'], e['added']),
          };
          labels.addAll([for (final l in lines.keys) l.split(' | ').last]);
          expect(
            {
              for (final g in d.groups)
                for (final e in g.entries)
                  '${g.heading} | ${e.label}':
                      '${([for (final x in e.parts) x.text], e.added)}',
            },
            {for (final l in lines.entries) l.key: '${l.value}'},
            reason: d.door.title,
          );
        }
        expect(menu.count, labels.length);

        final s = saveOf(form: sanaForm, person: p);
        final record = want['record'] as _Json;
        expect(s.staff.departmentId, record['department']);
        expect(s.staff.role, record['role']);
        expect(s.staff.enabled, record['enabled']);
        expect(s.staff.permsConfigured, isTrue);
        expect(s.staff.perms, record['perms']);
        expect(savedStaff(s).costAccess, record['costAccess']);
        expect(s.finance?.toMap(), record['finance']);
        expect(s.newLogin, isTrue);
      });
    }
  });

  group('The words of the page', () {
    String now(String steps, [int level = 0]) =>
        plainWords(pressed(steps).sentence(level));

    test('nothing yet, with and without a name', () {
      expect(
        plainWords(AccessEdit.create().sentence()),
        'Nothing is given yet. Choose a department.',
      );
      expect(now(''), 'Sana opens nothing yet. Choose a department.');
    });

    test('four lengths, the first that fits is taken', () {
      const steps =
          'all sales, all web, flip sales insights, flip acc vendors, '
          'flip web sheets';
      expect(
        [for (var i = 0; i < 4; i++) now(steps, i)],
        [
          'Sana gets the usual Sales and Website menus without CRM Insights, '
              'plus Vendor statements and Google Sheets.',
          'Sana gets Sales and Website without CRM Insights, '
              'plus Vendor statements and Google Sheets.',
          'Sana gets Sales and Website without CRM Insights, '
              'plus Vendor statements and Google Sheets.',
          'Sana gets Sales and Website without 1 option of Sales, '
              'plus Vendor statements and 1 from Website.',
        ],
      );
      expect(now('desk hotel', 1), 'Sana gets the Hotel desk.');
    });

    test('money stands apart, for the amber sign', () {
      final words = pressed('all sales, flip acc vendors').sentence();
      expect(
        [
          for (final w in words)
            if (w.tone == AccessTone.money) w.text,
        ],
        ['Vendor statements'],
      );
      expect(
        [
          for (final w in words)
            if (w.tone == AccessTone.name) w.text,
        ],
        ['Sales'],
      );
    });

    test('of somebody who is there already: what this save changes', () {
      String change(String was, String steps) {
        final e = AccessEdit.open(pressed(was).person);
        return plainWords(pressed(steps, on: e).sentence());
      }

      const sales = 'all sales';
      expect(change(sales, ''), 'Sana gets the usual Sales menu.');
      expect(
        change(sales, 'flip acc vendors'),
        'Sana will also see Vendor statements.',
      );
      expect(
        change(sales, 'flip acc vendors, flip sales insights'),
        'Sana will also see Vendor statements, and no longer CRM Insights.',
      );
      expect(
        change(sales, 'flip sales insights'),
        'Sana will no longer see CRM Insights.',
      );
      expect(change(sales, 'all ops'), 'Sana will also see all of Operations.');
      expect(
        change('all sales, all ops', 'none ops'),
        'Sana will no longer see Operations.',
      );
      expect(
        change('desk hotel', 'desk visa'),
        'Sana moves to the Visa desk, with its usual menu.',
      );
      expect(change(sales, 'role manager'), 'Sana becomes Admin (Manager).');
      expect(
        change(sales, 'fine bookings.cancel'),
        'Sana may no longer cancel a booking.',
      );
      expect(
        change(sales, 'fine bookings.voucher'),
        'Sana may now issue a service voucher.',
      );
      expect(
        change(sales, 'fine invoices.totals'),
        'Sana may now see the totals, outstanding and collected.',
      );
      expect(
        change(sales, 'fine bookings.cancel, fine bookings.voucher'),
        '2 finer rights change for Sana.',
      );
      // Accounts leaves with its last own option, not with its desk.
      expect(
        change('desk hotel, all acc', 'none acc'),
        'Sana will no longer see Accounts.',
      );
      expect(
        change('all sales, all acc', 'flip acc desk'),
        'Sana will no longer see the Accounts desk.',
      );
    });

    test('a switch says what it really does', () {
      String line(String steps, AccessSwitch o) =>
          pressed(steps).person.lineOf(o);
      const sales = 'all sales';
      expect(
        line('$sales, fine bookings.change', AccessSwitch.bookings),
        'Looks only, cannot change',
      );
      expect(
        line('$sales, fine bookings.cancel', AccessSwitch.bookings),
        'Cannot cancel a booking',
      );
      expect(
        line('$sales, fine leads.work', AccessSwitch.leads),
        'Looks only, cannot take one',
      );
      expect(
        line('$sales, fine quotes.make', AccessSwitch.quotes),
        'Looks only, cannot make one',
      );
      expect(
        line('$sales, fine invoices.change', AccessSwitch.invoices),
        'Looks, prints and sends',
      );
      expect(
        line(
          '$sales, fine invoices.change, fine invoices.send',
          AccessSwitch.invoices,
        ),
        'Looks only',
      );
      expect(
        line(
          'flip acc costs, fine costs.enter, fine costs.change',
          AccessSwitch.costs,
        ),
        'Sees them, changes nothing',
      );
      expect(
        line('all web, fine rates.publish', AccessSwitch.rates),
        'Cannot publish a rate',
      );
      // The two statements widen together; the desk's own are locked.
      expect(line(sales, AccessSwitch.agents), 'Own accounts only');
      expect(
        line('$sales, flip acc every', AccessSwitch.agents),
        'Every agent',
      );
      expect(line(sales, AccessSwitch.desk), 'Closed to other departments');
      const desk = '$sales, flip acc desk';
      expect(line(desk, AccessSwitch.desk), 'Opens all of this');
      expect(line(desk, AccessSwitch.agents), 'Comes with the desk');
      expect(
        line(sales, AccessSwitch.approving),
        'Only with the Accounts desk',
      );
      expect(
        line('role manager', AccessSwitch.bookings),
        'Comes with the role',
      );
      expect(
        pressed(desk).person.labelOf(AccessSwitch.mreports),
        'Reports & Statements',
      );
      // Importing names has no screen before the next release; whoever posts
      // has the one of today.
      expect(
        line(sales, AccessSwitch.names),
        'The screen comes with the next release',
      );
      expect(
        line('$sales, flip acc post', AccessSwitch.names),
        'Names only, nothing posted',
      );
    });
  });

  group('What a press says', () {
    String? says(String before, String step) =>
        pressed(step, on: pressed(before)).message?.text;

    test('money, every one of them', () {
      const said = {
        'flip sales everylead':
            'Every lead given. Sana sees the leads of every colleague.',
        'flip web master':
            'Service Rate Management given. Sana sees what vendors charge us.',
        'flip acc vendors':
            'Vendor statements given. Sana sees what we owe vendors.',
        'flip acc every':
            'Statements of every account given. Sana opens the statement of '
            'every agent and customer.',
        'flip acc post':
            'Post service sheets to accounts given. Sana writes sales and '
            'costs into the books.',
        'flip acc costs':
            'Purchase costs given. Sana sees what vendors charge us.',
        'flip acc mreports':
            'Money reports given. Sana sees who sold how much.',
        'flip acc profit': 'Profit given. Sana sees what we earn.',
        'flip acc desk':
            'The Accounts desk given. Sana opens the whole ledger, bank and '
            'vouchers. Purchase costs open with it.',
      };
      for (final MapEntry(:key, :value) in said.entries) {
        final e = pressed(key, on: pressed('all sales'));
        expect(e.message?.text, value);
        expect(e.message?.money, isTrue, reason: key);
      }
      expect(
        says('all sales, flip acc desk', 'flip acc void'),
        'Approve and void entries given. Sana approves entries and strikes '
        'them out.',
      );
      expect(
        says('all sales, flip acc vendors', 'flip acc vendors'),
        'Vendor statements taken away.',
      );
    });

    test('what comes and goes along', () {
      expect(
        says('', 'flip ops hotel'),
        'Hotel check-ins given. Booking CRM opens with it.',
      );
      expect(
        says('flip ops hotel', 'flip ops bookings'),
        'Booking CRM taken away. Hotel check-ins goes with it.',
      );
      expect(
        says('all sales, flip acc desk', 'flip acc desk'),
        'The Accounts desk taken away. Purchase costs go with it.',
      );
    });

    test('a card, a desk, a role', () {
      expect(says('', 'all sales'), isNull);
      expect(says('flip sales leads', 'all sales'), 'All of Sales given.');
      expect(
        says('', 'all acc'),
        'All of Accounts given: ledger, bank, vouchers and purchase costs. '
        'Not profit.',
      );
      expect(
        says('all sales', 'none sales'),
        'Sales taken away. 5 options of Accounts go with it.',
      );
      expect(
        says('all sales, all ops', 'none sales'),
        'Sales taken away. 4 options of Accounts go with it. '
        'Booking CRM, Group Tickets, Service Catalogue, Reports and '
        'Documents stay for Operations.',
      );
      expect(
        says('all sales, flip ops visa, flip ops hotel', 'flip ops transport'),
        'That is all of Operations now.',
      );
      expect(
        says('all web, flip web rates, flip web seats', 'flip web documents'),
        'That was the last of Website.',
      );
      expect(says('', 'desk hotel'), 'Hotel desk: its usual menu is given.');
      expect(
        says('all sales', 'role manager'),
        'Sana is Admin (Manager) now and opens every department.',
      );
      expect(
        says('all sales', 'role deptAdmin'),
        'Sana is Department Admin now. User Management comes with it.',
      );
      expect(
        says('all sales, role manager', 'role staff'),
        'Sana is a Staff Member again, with what was given before.',
      );
      expect(
        says('all sales, all ops, flip acc vendors', 'usual'),
        'Back to the usual Sales and Operations menus.',
      );
      expect(
        says(
          'flip acc costs, fine costs.enter, fine costs.change',
          'fine costs.see',
        ),
        'Purchase costs taken away: nothing of it was left on.',
      );
      // A calm single switch says nothing.
      expect(says('all sales', 'flip sales insights'), isNull);
    });

    test('the same as a colleague', () {
      final e = pressed('all web');
      final bilal = pressed('all sales, flip acc vendors').person
        ..name = 'Bilal Example';
      e.sameAs(bilal);
      expect(
        e.message?.text,
        'Sana opens the same as Bilal, Vendor statements too.',
      );
      expect(e.person.name, 'Sana Sample');
      expect(e.person.key, bilal.key);
    });
  });

  group('The way back', () {
    test('Undo gives the person as before that one step, finer rights too, '
        'and is gone at the next change', () {
      final e = pressed('all sales, fine bookings.cancel');
      final before = e.person.key;
      pressStep(e, 'none sales');
      expect(e.canUndo, isTrue);
      expect(e.person.opensSomething, isFalse);
      e.undo();
      expect(e.person.key, before);
      expect(e.person.fineOn(FineRight.cancelBookings), isFalse);
      expect(e.canUndo, isFalse);
      expect(e.message, isNull);

      pressStep(e, 'none sales');
      pressStep(e, 'flip sales reports');
      expect(e.canUndo, isFalse, reason: 'a calm switch was the last change');

      // What came along with Sales still leaves with it.
      final again = pressed('all sales, flip acc vendors')..undo();
      pressStep(again, 'none sales');
      expect(again.person.opensSomething, isFalse);
    });

    test('from Manager and back again', () {
      final e = pressed('all sales, flip acc vendors, fine leads.import');
      final before = e.person.key;
      pressStep(e, 'role manager');
      expect(e.person.isManager, isTrue);
      expect(e.person.cardOf(AccessCard.sales).word, 'All, with the role');
      pressStep(e, 'role staff');
      expect(e.person.key, before);
    });

    test('nothing to save while nothing is given or nothing changed', () {
      final e = AccessEdit.create(name: 'Sana Sample');
      expect(e.maySave, isFalse);
      expect(pressed('all sales', on: e).maySave, isTrue);

      final open = AccessEdit.open(pressed('all sales').person);
      expect(open.maySave, isFalse);
      pressStep(open, 'flip sales insights');
      expect(open.maySave, isTrue);
      pressStep(open, 'flip sales insights');
      expect(open.changed, isFalse, reason: 'back as it was');
    });
  });

  group('What the server cannot refuse is not offered', () {
    test('the desk\'s own options are locked, and the totals no finer '
        'right beside it', () {
      final p = pressed('all sales, flip acc desk').person;
      for (final o in [
        ...kForAnyDepartment,
        AccessSwitch.vendors,
        AccessSwitch.every,
        AccessSwitch.post,
      ]) {
        expect(p.held[o]!.locked, isTrue, reason: o.label);
        expect(p.flip(AccessCard.acc, o).refused, isTrue);
      }
      bool offered(AccessPerson p, FineRight f) => AccessCard.values.any(
        (c) => p.fineIn(c).values.any((l) => l.contains(f)),
      );
      expect(offered(p, FineRight.totals), isFalse);
      expect(offered(pressed('all sales').person, FineRight.totals), isTrue);
      // The Manager's role does not carry them: by name, in his locked card.
      expect(offered(pressed('role manager').person, FineRight.totals), isTrue);
    });

    test('approving waits for the desk, and goes with it', () {
      final e = pressed('all sales');
      expect(
        e.person.flip(AccessCard.acc, AccessSwitch.approving).refused,
        isTrue,
      );
      pressed('flip acc desk, flip acc void, flip acc desk', on: e);
      expect(e.person.has(AccessSwitch.approving), isFalse);
      expect(e.person.key, pressed('all sales').person.key);
    });

    test('Quotations switched off beside the desk: looked at, not made', () {
      final p = pressed('all sales, all acc, flip sales quotes').person;
      expect(p.held[AccessSwitch.quotes]!.through, AccessSwitch.desk);
      expect(p.finelyHas(FineRight.makeQuotes), isFalse);
      expect(
        plainWords(p.sentence()),
        'Sana gets the usual Sales and Accounts menus without Quotations.',
      );
      final (staff, _) = saved(p);
      expect(holds(staff, AccessOption.quotations), isTrue);
      expect(holds(staff, AccessOption.makeQuotations), isFalse);
    });
  });

  test('every option stands in a card, with an icon and words', () {
    for (final o in AccessSwitch.values) {
      expect(AccessCard.values.where((c) => c.holds(o)), isNotEmpty);
      expect(o.icon, matches(RegExp(r'^[a-z_]+$')));
      expect(o.line, isNotEmpty);
      expect(o.money, o.opens.isNotEmpty);
    }
    for (final f in FineRight.values) {
      expect(f.of.id, isNotEmpty);
      expect(f.gives, isNotEmpty);
    }
    expect(kDeskOpens, hasLength(16));
    expect(
      {for (final r in StaffRole.values) r}.difference({...kRoleLines.keys}),
      isEmpty,
    );
  });
}
