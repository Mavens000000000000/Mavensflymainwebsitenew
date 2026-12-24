/// How a staff record becomes the person on the CEO's page, what Save
/// writes, and that the menu stays what it is.
///
/// Three promises are held here, for the logins of today and for hundreds of
/// made-up ones: nobody's menu changes by going live but for the lines named
/// in [_todaysMenu]; opened and saved without a change, nobody loses a
/// screen; and page, menu and the one question always say the same.
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/access_model.dart';
import 'package:mavensfly/data/models/access_options.dart';
import 'package:mavensfly/data/models/access_record.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/permissions.dart';

import 'support/access_people.dart';

StaffMember _login(
  Department d, {
  StaffRole role = StaffRole.staff,
  Map<String, bool> perms = const {},
  Map<String, bool> costs = const {},
}) => StaffMember(
  email: 'omar@example.test',
  name: 'Omar Sample',
  department: d,
  role: role.id,
  perms: perms,
  permsConfigured: true,
  costAccess: costs,
);

/// The list of a department as the old editor saved it, with more ticks and
/// without some.
StaffMember _listed(
  Department d, {
  StaffRole role = StaffRole.staff,
  List<String> plus = const [],
  List<String> minus = const [],
  Map<String, bool> costs = const {},
}) => _login(
  d,
  role: role,
  costs: costs,
  perms: withPermPrerequisites({
    for (final k in recommendedPerms(d, role.id))
      if (!minus.contains(k)) k: true,
    for (final k in plus) k: true,
  }),
);

const _deskTicks = ['accounts.desk', 'accounts.view', 'accounts.post'];
final _costActions = [for (final (action, _, _) in kCostActions) action];
final _departments = [
  for (final d in Department.values)
    if (d != Department.superAdmin) d,
];

// ───────────────────────── the menu before the module ───────────────────

/// The menu as the dashboard drew it before the module, gate by gate, with
/// what this release changes in it.
List<String> _todaysMenu(StaffMember m, AccessDoor door) {
  final ceo = m.department == Department.superAdmin;
  final manager = m.role == StaffRole.systemAdmin.id;
  final books = ceo || (m.worksAccounts && staffCan(m, 'accounts.view'));
  bool can(String key) => staffCan(m, key);
  final bookings = can('bookings.view');
  final parties = books || (manager && !m.worksAccounts);
  final statements =
      holds(m, AccessOption.agentStatements) &&
      holds(m, AccessOption.customerStatements);
  final all = <(String, String, bool)>[
    ('Dashboard', 'OVERVIEW', true),
    ('Reports', 'REPORTS', true),
    // The server's answer: also the usual of a login of All desks whose list
    // is empty, and nobody's without a booking or a posting right.
    ('Visa Travel Tracking', 'REPORTS', holds(m, AccessOption.visaTravel)),
    ('Documents', 'CONTENT & SYSTEM', true),
    (
      'Service Rate Management',
      'CONTENT & SYSTEM',
      ceo ||
          can('rates.manage') ||
          (manager && m.department != Department.accounts),
    ),
    // Was drawn for everybody, and refused to whoever has no right to them.
    ('Quotations', 'OVERVIEW', can('quotations.view')),
    ('Service Catalogue', 'SALES', can('rates.view') || books),
    ('Website Leads', 'OVERVIEW', can('crm.view')),
    ('CRM Insights', 'SALES', can('crm.insights')),
    ('Booking CRM', 'OPERATIONS', bookings),
    ('Transport dispatch', 'OPERATIONS', bookings),
    ('Hotel check-ins', 'OPERATIONS', bookings),
    ('Google Sheets', 'CONTENT & SYSTEM', can('sheets.view')),
    ('Invoices & Receipts', 'SALES', can('invoices.view')),
    // New: the statements of the selling desks.
    (
      'Agent & customer statements',
      'SALES',
      statements && door != AccessDoor.ceo,
    ),
    ('Group Tickets', 'SALES', can('groupTickets.view')),
    ('Import & Posting', 'OPERATIONS', !books && can('bookings.update')),
    for (final l in const [
      'Finance Dashboard',
      'Chart of Accounts',
      'General Ledger',
      'Bank Reconciliation',
    ])
      (l, 'FINANCE', books),
    for (final l in const ['Customers', 'Travel Agents', 'Vendors'])
      (l, 'FINANCE', parties),
    for (final l in const [
      'Statements',
      'Posting Center',
      'Vouchers',
      'Bank & Cash',
    ])
      (l, 'FINANCE', books),
    ('Service Costing', 'FINANCE', books && can('accounts.costing')),
    ('Reports & Statements', 'FINANCE', books && can('accounts.reports')),
    // They refuse everybody but the CEO, and stay with him.
    for (final l in const ['Tax & Charges', 'Document Branding'])
      (l, 'FINANCE', ceo),
    ('User Management', 'CONTENT & SYSTEM', can('users.view')),
    for (final l in const [
      'WhatsApp Templates',
      'Twilio / WhatsApp Setup',
      'Email & AI Setup',
      'System Logs',
      'Settings',
    ])
      (l, 'CONTENT & SYSTEM', ceo),
  ];
  Iterable<(String, String)> plan(List<(String, List<String>)> rail) => [
    for (final (heading, labels) in rail)
      for (final l in labels)
        if (all.any((s) => s.$1 == l && s.$3)) (heading, l),
  ];
  Iterable<(String, String)> under(
    String group, {
    String? as,
    List<String>? only,
  }) => [
    for (final (label, g, yes) in all)
      if (g == group && yes && (only == null || only.contains(label)))
        (as ?? g, label),
  ];
  const tools = [
    'Google Sheets',
    'User Management',
    'Documents',
    'Service Rate Management',
  ];
  final lines = switch (door) {
    AccessDoor.sales => [
      ...plan(const [
        ('OVERVIEW', ['Dashboard']),
        (
          'SALES',
          ['Service Catalogue', 'Website Leads', 'Quotations', 'CRM Insights'],
        ),
        (
          'BOOKINGS & BILLING',
          [
            'Booking CRM',
            'Invoices & Receipts',
            'Agent & customer statements',
            'Group Tickets',
          ],
        ),
        ('REPORTS', ['Reports']),
      ]),
      ...under('CONTENT & SYSTEM', only: tools),
    ],
    AccessDoor.operations => [
      ...plan(const [
        ('OVERVIEW', ['Dashboard']),
        ('BOOKINGS', ['Booking CRM']),
        ('VISA DESK', ['Visa Travel Tracking']),
        ('HOTEL DESK', ['Hotel check-ins']),
        ('TRANSPORT DESK', ['Transport dispatch']),
        ('TICKETING DESK', ['Group Tickets']),
        ('RATES (READ ONLY)', ['Service Catalogue']),
        ('REPORTS', ['Reports']),
      ]),
      ...under('CONTENT & SYSTEM', only: tools),
    ],
    AccessDoor.website => plan(const [
      ('OVERVIEW', ['Dashboard']),
      ('WEBSITE', ['Google Sheets']),
      ('RATES FOR SALES', ['Group Tickets']),
      ('BROCHURES & MEDIA', ['Service Catalogue', 'Documents']),
    ]),
    AccessDoor.finance => [
      if (books) ('FINANCE', 'Finance Dashboard'),
      ...under('SALES', as: 'FINANCE', only: const ['Invoices & Receipts']),
      ...under('FINANCE').where((l) => l.$2 != 'Finance Dashboard'),
      if (!ceo)
        for (final (_, label, yes) in [for (final s in all) (s.$2, s.$1, s.$3)])
          if (yes &&
              const [
                'Dashboard',
                'Quotations',
                'Booking CRM',
                'Service Catalogue',
              ].contains(label))
            ('SALES RECORDS', label),
      ...under('REPORTS'),
      ...under('CONTENT & SYSTEM', only: const ['Documents']),
    ],
    _ => [
      for (final g in const [
        'OVERVIEW',
        'SALES',
        'OPERATIONS',
        'FINANCE',
        'REPORTS',
        'CONTENT & SYSTEM',
      ])
        ...under(
          g,
          only: door == AccessDoor.admin && g == 'FINANCE'
              ? const ['Customers', 'Travel Agents', 'Vendors']
              : null,
        ),
    ],
  };
  return [for (final (heading, label) in lines) '$heading | $label'];
}

/// The doors as they were, by department and role.
Set<AccessDoor> _todaysDoors(StaffMember m) => {
  if (m.role == StaffRole.systemAdmin.id) AccessDoor.admin,
  if (!const [
    Department.accounts,
    Department.operations,
    Department.digitalMarketing,
  ].contains(m.department))
    AccessDoor.sales,
  if (kOperationsDepartments.contains(m.department.id)) AccessDoor.operations,
  if (m.department == Department.digitalMarketing ||
      (m.perms.isNotEmpty &&
          (staffCan(m, 'content.edit') || staffCan(m, 'marketing.manage'))))
    AccessDoor.website,
  if (m.worksAccounts) AccessDoor.finance,
};

// ─────────────────────── what must always be true ───────────────────────

const _screens = {
  AccessSwitch.catalogue: AccessScreen.catalogue,
  AccessSwitch.leads: AccessScreen.leads,
  AccessSwitch.quotes: AccessScreen.quotations,
  AccessSwitch.insights: AccessScreen.insights,
  AccessSwitch.bookings: AccessScreen.bookings,
  AccessSwitch.invoices: AccessScreen.invoices,
  AccessSwitch.tickets: AccessScreen.tickets,
  AccessSwitch.reports: AccessScreen.reports,
  AccessSwitch.documents: AccessScreen.documents,
  AccessSwitch.sheets: AccessScreen.googleSheets,
  AccessSwitch.visa: AccessScreen.visaTravel,
  AccessSwitch.hotel: AccessScreen.hotel,
  AccessSwitch.transport: AccessScreen.transport,
  AccessSwitch.master: AccessScreen.rateManagement,
  AccessSwitch.desk: AccessScreen.vouchers,
};

/// Saves [p] over [old] and holds page, record, menu and answers together.
(StaffMember, FinanceUser?) _allTrue(
  AccessPerson p,
  String who, {
  StaffMember? old,
  FinanceUser? finance,
}) {
  final step = saveOf(
    form: old ?? sanaForm,
    person: p,
    old: old,
    oldFinance: finance,
  );
  final (m, fin) = saved(p, old: old, finance: finance);
  final e = p.held;

  // A switch that is on gives what it says, one that is off gives nothing.
  for (final o in AccessSwitch.values) {
    if (o == AccessSwitch.approving) {
      final yes = m.worksAccounts && (fin?.can('void') ?? true);
      expect(yes, e.containsKey(o), reason: '$o: $who');
    } else if (o == AccessSwitch.costs) {
      expect(
        kCostActions.any((a) => canCost(m, a.$1)),
        e.containsKey(o),
        reason: '$o: $who',
      );
    } else if (e.containsKey(o)) {
      expect(holds(m, o.gives.first), isTrue, reason: '$o: $who');
    } else if (o != AccessSwitch.rates &&
        // Carried for another reason: confirmed quotations, a customer's
        // details. The menu below says that no screen opens by it.
        o != AccessSwitch.quotes &&
        o != AccessSwitch.leads &&
        // The server's list gives it to a Manager who works as Accounts.
        !(p.isManager && o == AccessSwitch.mreports)) {
      expect(holds(m, o.gives.first), isFalse, reason: '$o: $who');
    }
  }
  for (final f in FineRight.values) {
    final right = f.gives.first;
    final byRole = e[f.of]?.by == HeldBy.role && f != FineRight.totals;
    if (byRole || (p.isManager && !e.containsKey(f.of))) continue;
    expect(
      holds(m, right),
      f == FineRight.totals && e.containsKey(AccessSwitch.desk)
          ? isTrue
          : p.finelyHas(f),
      reason: '${f.id}: $who',
    );
  }

  // The preview is the menu of the record, and has a line for every switch.
  final preview = previewOf(p, old: old);
  expect(
    {
      for (final d in preview.doors)
        d.door: [
          for (final g in d.groups)
            for (final x in g.entries) '${g.heading} | ${x.label}',
        ],
    },
    {for (final d in doorsOf(m)) d: menuLines(m, d)},
    reason: who,
  );
  final shown = {
    for (final d in preview.doors)
      for (final g in d.groups)
        for (final x in g.entries) x.screen,
  };
  for (final MapEntry(key: o, value: screen) in _screens.entries) {
    expect(shown.contains(screen), e.containsKey(o), reason: '$o: $who');
  }

  // Broken off before the cost switches: nothing is open that was neither
  // open before nor chosen now.
  for (final o in AccessOption.values) {
    if (holds(step.staff, o) && !holds(m, o)) {
      expect(old != null && holds(old, o), isTrue, reason: '${o.id}: $who');
    }
  }

  // Opened again it is the same person, and there is nothing to save.
  final again = readAccess(m, fin);
  expect(
    [for (final o in again.held.keys) o.name]..sort(),
    [for (final o in e.keys) o.name]..sort(),
    reason: who,
  );
  for (final f in FineRight.values) {
    if (e[f.of]?.by == HeldBy.role && f != FineRight.totals) continue;
    expect(again.finelyHas(f), p.finelyHas(f), reason: '${f.id}: $who');
  }
  expect(again.role, p.role);
  expect(again.logins, p.logins, reason: who);
  final second = saveOf(form: m, person: again, old: m, oldFinance: fin);
  expect(second.staff.perms, m.perms, reason: who);
  expect(second.staff.departmentId, m.departmentId, reason: who);
  expect(second.finance, isNull, reason: who);
  expect(second.costs, isNull, reason: who);
  return (m, fin);
}

String? _randomPress(Random r, AccessEdit e) {
  final p = e.person;
  T one<T>(List<T> list) => list[r.nextInt(list.length)];
  final card = p.isManager ? AccessCard.acc : one(AccessCard.values);
  switch (r.nextInt(12)) {
    case 0 || 1:
      e.pressCard(card, all: true);
      return 'all ${card.name}';
    case 2:
      e.pressCard(card, all: false);
      return 'none ${card.name}';
    case 3 when !p.isManager:
      final desk = one(AccessDesk.values);
      e.chooseDesk(desk);
      return 'desk ${desk.name}';
    case 4 when r.nextInt(3) == 0:
      final role = one(StaffRole.values);
      e.chooseRole(role);
      return 'role ${role.id}';
    case 5 when p.given.isNotEmpty || p.isManager:
      e.backToUsual();
      return 'usual';
    case 6 || 7:
      final fine = [
        for (final c in AccessCard.values)
          for (final list in p.fineIn(c).values)
            for (final f in list)
              if (!f.needsDesk || p.has(AccessSwitch.desk)) f,
      ];
      if (fine.isEmpty) return null;
      final f = one(fine);
      e.pressFine(f);
      return 'fine ${f.id}';
    default:
      final s = p.cardOf(card);
      final o = one([...s.switches, ...s.extras]);
      e.press(card, o);
      return 'flip ${card.name} ${o.id}';
  }
}

/// A login as the old editor could have left it.
(StaffMember, FinanceUser?) _randomLogin(Random r) {
  T one<T>(List<T> list) => list[r.nextInt(list.length)];
  final d = one(_departments);
  final role = one(const [
    StaffRole.staff,
    StaffRole.staff,
    StaffRole.deptAdmin,
    StaffRole.systemAdmin,
  ]);
  final keys = [
    for (final m in kPermCatalog)
      for (final (action, _) in m.actions) '${m.id}.$action',
  ];
  final list = {
    if (r.nextInt(4) > 0) ...recommendedPerms(d, role.id),
    if (r.nextInt(5) == 0) 'accounts.desk',
  };
  for (var i = r.nextInt(6); i > 0; i--) {
    final k = one(keys);
    list.contains(k) ? list.remove(k) : list.add(k);
  }
  return (
    _login(
      d,
      role: role,
      perms: withPermPrerequisites({for (final k in list) k: true}),
      costs: switch (r.nextInt(8)) {
        0 => {'add': true},
        1 => {'custom': true, one(_costActions): true, 'view': true},
        2 => {
          for (final a in _costActions)
            if (r.nextBool()) a: true,
        },
        _ => const {},
      },
    ),
    r.nextInt(4) > 0
        ? null
        : FinanceUser(
            email: 'omar@example.test',
            admin: r.nextInt(4) == 0,
            perms: {
              for (final (k, _) in FinanceUser.allPerms)
                if (r.nextBool()) k: true,
            },
          ),
  );
}

void main() {
  group('The menu of today', () {
    void same(StaffMember m) {
      final who = '${m.department.id} ${m.role} ${m.perms.keys.join(' ')}';
      final doors = m.department == Department.superAdmin
          ? {...doorsOf(m), AccessDoor.ceo}
          : doorsOf(m).toSet();
      if (m.department != Department.superAdmin) {
        expect(doors, _todaysDoors(m), reason: who);
      }
      for (final d in doors) {
        expect(menuLines(m, d), _todaysMenu(m, d), reason: '$d: $who');
      }
    }

    test('every department, every role, never set up or with its list, and '
        'with the Accounts desk', () {
      same(_login(Department.superAdmin));
      for (final d in _departments) {
        for (final role in StaffRole.values) {
          same(_login(d, role: role));
          same(_listed(d, role: role));
          same(_listed(d, role: role, plus: _deskTicks));
        }
      }
    });

    test('lists made by hand', () {
      final r = Random(24);
      var seen = 0;
      while (seen < 300) {
        final (m, _) = _randomLogin(r);
        // One kind of statement alone needs a new right by name.
        same(m);
        seen++;
      }
    });

    test('nobody gets one behind a door that is not his', () {
      final m = _listed(Department.sales);
      for (final d in AccessDoor.values) {
        expect(menuOf(m, d).isEmpty, d != AccessDoor.sales, reason: '$d');
      }
      expect(menuOf(null, AccessDoor.sales), isEmpty);
    });
  });

  group('Opened and saved without a change', () {
    /// What a save alters although nobody pressed anything: rights gained
    /// and lost, by the one question.
    (Set<String>, Set<String>) altered(StaffMember m, [FinanceUser? finance]) {
      final (after, _) = _allTrue(
        readAccess(m, finance),
        '${m.department.id} ${m.role} ${m.perms}',
        old: m,
        finance: finance,
      );
      final lost = screensIn(m).difference(screensIn(after));
      expect(lost, isEmpty, reason: '${m.department.id} ${m.perms}');
      return (
        rightsOf(after).difference(rightsOf(m)),
        rightsOf(m).difference(rightsOf(after)),
      );
    }

    test('nobody with the list of his department loses or gains a right', () {
      for (final d in _departments) {
        for (final role in StaffRole.values) {
          final (gained, lost) = altered(_listed(d, role: role));
          // The same right under its own name: the old key of the
          // Procurement Desk issues the vouchers today.
          final vouchers =
              role != StaffRole.systemAdmin &&
              kDepartmentDefaults[d]!.contains('procurement.manage');
          expect(gained, vouchers ? {'vouchers.issue'} : isEmpty, reason: '$d');
          // The Website door has no Reports.
          final website =
              role != StaffRole.systemAdmin && d == Department.digitalMarketing;
          expect(lost, website ? {'reports.view'} : isEmpty, reason: '$d');
        }
      }
    });

    test('nor does somebody whose list was made by hand', () {
      final r = Random(7);
      for (var i = 0; i < 400; i++) {
        final (m, fin) = _randomLogin(r);
        altered(m, fin);
      }
    });

    test('an accountant keeps what the CEO took from him', () {
      final m = _listed(
        Department.accounts,
        minus: ['invoices.create', 'quotations.view'],
      );
      final p = readAccess(m);
      expect(p.held[AccessSwitch.invoice], isNull);
      expect(
        plainWords(p.sentence()),
        'Omar gets the usual Accounts menu without Post an invoice and '
        'Quotations.',
      );
      final (gained, lost) = altered(m);
      expect(gained, isEmpty);
      expect(lost, isEmpty);
      // Given anew, the desk is whole again.
      p.flip(AccessCard.acc, AccessSwitch.desk);
      p.flip(AccessCard.acc, AccessSwitch.desk);
      expect(p.held[AccessSwitch.invoice]?.by, HeldBy.desk);
    });

    test('Service Costing stays with single cost switches', () {
      final m = _listed(
        Department.accounts,
        costs: {'custom': true, 'view': true, 'add': true},
      );
      expect(screensIn(m), contains('Service Costing'));
      final (staff, _) = saved(readAccess(m), old: m);
      expect(screensIn(staff), contains('Service Costing'));
      expect(staff.costAccess, m.costAccess);
      // Somebody who has the costs by the desk alone never had the screen.
      final desk = _listed(Department.sales, plus: _deskTicks);
      expect(screensIn(desk), isNot(contains('Service Costing')));
      final (after, _) = saved(readAccess(desk), old: desk);
      expect(screensIn(after), isNot(contains('Service Costing')));
    });

    test('a row of the list claims no change', () {
      for (final d in _departments) {
        if (d == Department.hr) continue;
        for (final role in StaffRole.values) {
          expect(listedDiff(_login(d, role: role)).isUsual, isTrue);
          expect(listedDiff(_listed(d, role: role)).isUsual, isTrue);
        }
      }
      final m = _listed(
        Department.sales,
        plus: ['accounts.profit'],
        minus: ['crm.insights', 'bookings.cancel'],
      );
      final d = listedDiff(m);
      expect(d.more, [AccessSwitch.profit]);
      expect(d.less, [AccessSwitch.insights]);
      expect(d.fine, 1);
    });
  });

  test('Whatever is pressed: page, menu and answers say the same', () {
    final r = Random(2026);
    for (var i = 0; i < 250; i++) {
      var (old, fin) = i.isEven ? (null, null) : _randomLogin(r);
      final e = old == null
          ? AccessEdit.create(name: 'Sana Sample')
          : AccessEdit.open(readAccess(old, fin));
      final presses = <String>['${old?.toMap()}'];
      for (var j = 1 + r.nextInt(7); j > 0; j--) {
        final before = e.person.key;
        final said = _randomPress(r, e);
        if (said == null) continue;
        presses.add(said);
        if (e.canUndo) {
          final after = e.person;
          e.undo();
          expect(e.person.key, before, reason: 'Undo: $presses');
          e.person = after;
        }
        if (r.nextInt(4) == 0 && e.person.opensSomething) {
          (old, fin) = _allTrue(e.person, '$presses', old: old, finance: fin);
          e.person = readAccess(old, fin);
          presses.add('saved');
        }
      }
      if (e.person.opensSomething) {
        _allTrue(e.person, '$presses', old: old, finance: fin);
      }
    }
  });

  group('The department on the record', () {
    String of(String steps) => pressed(steps).person.mainDepartment;

    test('Accounts is the department only with its desk', () {
      expect(of('all acc'), 'accounts');
      final p = pressed('all acc, flip acc desk').person;
      expect(p.given, isEmpty, reason: 'single options are left');
      final (m, _) = saved(p);
      expect(m.departmentId, 'sales');
      expect(m.worksAccounts, isFalse);
      expect(readAccess(m).has(AccessSwitch.vendors), isTrue);
    });

    test('Operations is never the one of somebody who sells', () {
      expect(of('all ops'), 'operations');
      expect(of('all ops, all sales'), 'sales');
      expect(of('all ops, flip sales quotes'), 'sales');
      final m = _listed(Department.operations, plus: ['quotations.manage']);
      expect(readAccess(m).mainDepartment, 'sales');
    });

    test('stays as it is while no department changes', () {
      final m = _listed(Department.tours, plus: ['crm.insights']);
      final p = readAccess(m);
      p.flip(AccessCard.acc, AccessSwitch.vendors);
      expect(p.mainDepartment, 'tours');
      p.giveAll(AccessCard.sales);
      expect(p.mainDepartment, 'sales');
    });
  });

  group('The states nobody drew', () {
    test('HR stays in HR until a department is given', () {
      for (final m in [_login(Department.hr), _listed(Department.hr)]) {
        final e = AccessEdit.open(readAccess(m));
        expect(e.person.logins, isTrue);
        expect(e.person.given, isEmpty);
        expect(
          plainWords(e.sentence()),
          'Omar gets only Reports, Documents and User Management.',
        );
        pressStep(e, 'flip acc agents');
        final (staff, _) = saved(e.person, old: m);
        expect(staff.departmentId, 'hr');
        expect(screensIn(staff), contains('User Management'));
        pressStep(e, 'all sales');
        expect(e.person.mainDepartment, 'sales');
      }
    });

    test('rights over logins without the role: one switch, once off it does '
        'not come back', () {
      final m = _listed(Department.sales, plus: ['users.view', 'users.edit']);
      final e = AccessEdit.open(readAccess(m));
      expect(e.person.logins, isTrue);
      expect(
        plainWords(e.sentence()),
        'Omar gets the usual Sales menu, plus User Management.',
      );
      final (kept, _) = saved(e.person, old: m);
      expect(holds(kept, AccessOption.users), isTrue);
      expect(holds(kept, AccessOption.setPasswords), isFalse);
      e.pressLogins();
      expect(e.changed, isTrue);
      expect(
        plainWords(e.sentence()),
        'Omar will no longer see User Management.',
      );
      final (gone, _) = saved(e.person, old: m);
      expect(holds(gone, AccessOption.users), isFalse);
      expect(readAccess(gone).logins, isFalse);
    });

    test('a department the console does not know: nothing is given until the '
        'CEO chooses', () {
      final m = StaffMember.fromMap('omar@example.test', const {
        'name': 'Omar Sample',
        'department': 'warehouse',
        'enabled': true,
        'perms': {'bookings.view': true},
      });
      final e = AccessEdit.open(readAccess(m));
      expect(e.person.unknownDepartment, isTrue);
      expect(e.person.opensSomething, isFalse);
      expect(e.maySave, isFalse);
      pressStep(e, 'all sales');
      final (staff, _) = saved(e.person, old: m);
      expect(staff.departmentId, 'sales');
      expect(readAccess(staff).unknownDepartment, isFalse);
    });

    test('a login never set up reads as the usual and may be saved so', () {
      for (final d in _departments) {
        if (d == Department.hr) continue;
        for (final role in const [StaffRole.staff, StaffRole.deptAdmin]) {
          final e = AccessEdit.open(readAccess(_login(d, role: role)));
          expect(e.person.setUp, isFalse);
          expect(e.changed, isFalse);
          expect(e.maySave, isTrue);
          expect(e.person.diff.isUsual, isTrue, reason: d.id);
        }
        // The costs and the finance record can say less.
        final less = readAccess(
          _login(d, costs: {'custom': true, 'add': true}),
          const FinanceUser(email: 'omar@example.test', perms: {'post': true}),
        );
        expect(less.has(AccessSwitch.approving), isFalse);
        expect(less.finelyHas(FineRight.enterCosts), isTrue);
        expect(less.finelyHas(FineRight.seeCosts), isFalse);
      }
    });

    test('a Manager of a later visit goes back to the usual of his '
        'department', () {
      for (final d in [Department.accounts, Department.tours]) {
        final m = _login(d, role: StaffRole.systemAdmin);
        final e = AccessEdit.open(readAccess(m));
        pressStep(e, 'role staff');
        expect(e.person.key, readAccess(_login(d)).usual.key, reason: d.id);
        expect(e.person.mainDepartment, d.id);
      }
    });
  });

  group('People outside Accounts who work as Accounts', () {
    final omar = _listed(Department.operations, plus: _deskTicks);
    final manager = _login(Department.sales, role: StaffRole.systemAdmin);

    test('are asked for once', () {
      expect(needsFinanceAnswer(omar), isTrue);
      expect(needsFinanceAnswer(manager), isTrue);
      expect(needsFinanceAnswer(_listed(Department.sales)), isFalse);
      expect(needsFinanceAnswer(_login(Department.accounts)), isFalse);
      expect(needsFinanceAnswer(_login(Department.superAdmin)), isFalse);
    });

    test('Keep: the mark and every right by name, nothing else', () {
      const finance = FinanceUser(
        email: 'omar@example.test',
        admin: true,
        perms: {'users': true},
      );
      for (final (m, fin) in [(omar, finance), (omar, null), (manager, null)]) {
        final s = saveOf(
          form: m,
          person: readAccess(m, fin),
          old: m,
          oldFinance: fin,
          keep: true,
        );
        expect(s.finance, isNull);
        expect(s.costs, isNull);
        expect(needsFinanceAnswer(s.staff), isFalse);
        expect(screensIn(s.staff), screensIn(m));
        expect(
          rightsOf(s.staff).difference({'vouchers.issue', 'rates.view'}),
          rightsOf(m).difference({'vouchers.issue', 'rates.view'}),
        );
      }
    });

    test('Take away: the desk and what hangs on it, not the own work', () {
      const finance = FinanceUser(email: 'omar@example.test', admin: true);
      final p = readAccess(omar, finance)..takeFinanceAway();
      final s = saveOf(form: omar, person: p, old: omar, oldFinance: finance);
      final after = savedStaff(s);
      expect(after.worksAccounts, isFalse);
      expect(s.finance?.enabled, isFalse);
      expect(s.costs, isEmpty, reason: 'they came with the desk');
      expect(holds(after, AccessOption.postSheets), isFalse);
      expect(
        screensIn(after),
        // Visa Travel Tracking came with the desk too.
        screensIn(_listed(Department.operations)),
      );
      expect(needsFinanceAnswer(after), isFalse);
      // Costs the CEO gave by name are his own decision, and stay.
      final byName = _listed(
        Department.operations,
        plus: _deskTicks,
        costs: {'add': true},
      );
      final q = readAccess(byName)..takeFinanceAway();
      expect(q.has(AccessSwitch.costs), isTrue);
    });

    test('Take away from a Manager: posting only, and the desk if he has '
        'it', () {
      final p = readAccess(manager)..takeFinanceAway();
      final (after, _) = saved(p, old: manager);
      expect(rightsOf(manager).difference(rightsOf(after)), {'posting.post'});
      expect(screensIn(after), screensIn(manager));
      final both = _login(
        Department.sales,
        role: StaffRole.systemAdmin,
        perms: withPermPrerequisites({'accounts.desk': true}),
      );
      final (less, _) = saved(readAccess(both)..takeFinanceAway(), old: both);
      expect(less.worksAccounts, isFalse);
      expect(holds(less, AccessOption.postSheets), isFalse);
    });
  });

  group('The finance record beside the desk', () {
    FinanceUser? written(
      String steps, {
      StaffMember? old,
      FinanceUser? finance,
    }) {
      final e = old == null
          ? AccessEdit.create(name: 'Sana Sample')
          : AccessEdit.open(readAccess(old, finance));
      return saveOf(
        form: old ?? sanaForm,
        person: pressed(steps, on: e).person,
        old: old,
        oldFinance: finance,
      ).finance;
    }

    test('is made with the desk, without approving, voiding or its users', () {
      final f = written('all sales, flip acc desk')!;
      expect(f.enabled, isTrue);
      expect(f.admin, isFalse);
      for (final k in ['approve', 'void', 'users']) {
        expect(f.can(k), isFalse, reason: k);
      }
      expect(f.can('post'), isTrue);
      final whole = written('all sales, flip acc desk, flip acc void')!;
      expect(whole.can('approve') && whole.can('void'), isTrue);
    });

    test('never opens again what an old one happens to say', () {
      const was = FinanceUser(
        email: 'omar@example.test',
        admin: true,
        enabled: false,
      );
      final m = _listed(Department.sales);
      expect(written('', old: m, finance: was), isNull);
      final f = written('flip acc desk', old: m, finance: was)!;
      expect(f.enabled, isTrue);
      expect(f.can('approve'), isFalse);
    });

    test('of somebody who is there keeps what the page does not show', () {
      const limited = FinanceUser(
        email: 'omar@example.test',
        perms: {'view': true, 'users': true},
      );
      final m = _listed(Department.accounts);
      final p = readAccess(m, limited);
      expect(p.has(AccessSwitch.approving), isFalse);
      expect(p.cardOf(AccessCard.acc).word, '11 of 12');
      expect(written('flip acc profit', old: m, finance: limited), isNull);
      final f = written('flip acc void', old: m, finance: limited)!;
      expect(f.perms, {
        'view': true,
        'users': true,
        'approve': true,
        'void': true,
      });
    });

    test('without one the desk has full authority: written as soon as '
        'something of it is taken', () {
      final m = _listed(Department.accounts);
      expect(readAccess(m).has(AccessSwitch.approving), isTrue);
      expect(written('flip acc profit', old: m), isNull);
      expect(written('flip acc void', old: m)!.can('void'), isFalse);
      final f = written('flip acc costs', old: m)!;
      expect(f.can('costing'), isFalse);
      expect(f.can('void'), isTrue);
    });

    test('is closed as the desk goes', () {
      const all = FinanceUser(email: 'omar@example.test', admin: true);
      final m = _listed(Department.sales, plus: _deskTicks);
      final f = written('flip acc desk', old: m, finance: all)!;
      expect(f.enabled, isFalse);
      expect(f.admin, isTrue, reason: 'nothing else of it is touched');
    });
  });

  test('The cost switches take their own route: the record says them as they '
      'stood', () {
    final first = saveOf(
      form: sanaForm,
      person: pressed('all sales, flip acc costs').person,
    );
    expect(first.staff.costAccess, {'custom': true});
    expect(first.costs, {'view': true, 'add': true, 'edit': true});

    final m = _listed(Department.accounts);
    final e = AccessEdit.open(readAccess(m));
    pressStep(e, 'fine costs.post');
    final less = saveOf(form: m, person: e.person, old: m);
    expect(less.staff.costAccess, {
      'custom': true,
      for (final a in _costActions) a: true,
    });
    expect(less.costs!.keys, isNot(contains('post')));
    expect(less.costs, hasLength(4));
  });

  group('Who saves', () {
    final old = StaffMember.fromMap('omar@example.test', const {
      'name': 'Omar Sample',
      'department': 'warehouse',
      'enabled': true,
      'role': 'deptAdmin',
      'perms': {'crm.view': true, 'crm.assign': true},
      'permsConfigured': true,
      'costAccess': {'add': true},
      'notify': {
        'events': {'lead.new': false},
      },
      'createdAt': '2026-01-02T03:04:05.000Z',
      'photoData': 'data:image/png;base64,AA==',
      'createdBy': 'ceo@example.test',
      'mustChangePassword': true,
    });

    test(
      'anybody but the CEO: the rights go back exactly as they were read',
      () {
        final e = AccessEdit.open(readAccess(old));
        pressed('all sales, all acc', on: e);
        final form = StaffMember.fromMap(old.email, {
          ...old.toMap(),
          'phone': '+923000000000',
        });
        final s = saveOf(form: form, person: e.person, old: old, byCeo: false);
        expect(s.staff.toMap(), {...old.toMap(), 'phone': '+923000000000'});
        expect(s.finance, isNull);
        expect(s.costs, isNull);
        // The preview he sees is the menu as it is.
        expect({
          for (final d in previewOf(e.person, old: old, byCeo: false).doors)
            d.door,
        }, doorsOf(old).toSet());
      },
    );

    test('a login a Manager opens starts with the usual of one department', () {
      final e = AccessEdit.create(name: 'Sana Sample')
        ..chooseOne(AccessCard.ops, AccessDesk.hotel);
      final s = saveOf(form: sanaForm, person: e.person, byCeo: false);
      expect(s.staff.departmentId, 'hotels');
      expect(s.staff.role, 'staff');
      expect(s.staff.perms, isEmpty);
      expect(s.staff.permsConfigured, isTrue);
      expect(s.newLogin, isTrue);
      final hotels = _login(Department.hotels);
      final preview = previewOf(e.person, byCeo: false);
      expect({for (final d in preview.doors) d.door}, doorsOf(hotels).toSet());
    });

    test('the CEO\'s own row has no rights to write', () {
      final ceo = _login(Department.superAdmin);
      final p = readAccess(ceo);
      expect(p.ceo, isTrue);
      expect(plainWords(p.sentence()), 'The CEO opens everything.');
      final s = saveOf(form: ceo, person: p, old: ceo);
      expect(s.staff.department, Department.superAdmin);
      expect(s.staff.perms, isEmpty);
      expect(s.finance, isNull);
      expect(previewOf(p, old: ceo).doors, hasLength(doorsOf(ceo).length));
    });

    test('everything that is no right rides along', () {
      final e = AccessEdit.open(readAccess(old));
      pressed('all sales', on: e);
      final s = saveOf(form: old, person: e.person, old: old);
      for (final k in [
        'notify',
        'photoData',
        'createdBy',
        'mustChangePassword',
        'phone',
        'enabled',
        'createdAt',
      ]) {
        expect(s.staff.toMap()[k], old.toMap()[k], reason: k);
      }
    });
  });

  group('Ticks that no switch decides about', () {
    test('stay while they still open something, and go with their '
        'department', () {
      final m = _listed(
        Department.sales,
        plus: ['packages.edit', 'content.edit', 'crm.assign'],
      );
      final (staff, _) = saved(readAccess(m), old: m);
      expect(staff.perms['packages.edit'], isTrue);
      expect(staff.perms['content.edit'], isTrue);
      expect(staff.perms.containsKey('crm.assign'), isFalse, reason: 'dead');

      final web = _listed(Department.digitalMarketing);
      final e = AccessEdit.open(readAccess(web));
      pressed('none web, all sales', on: e);
      final (moved, _) = saved(e.person, old: web);
      expect(moved.perms.containsKey('content.edit'), isFalse);
      expect(doorsOf(moved), [AccessDoor.sales]);
    });

    test('the old key of the vouchers goes with that right', () {
      final m = _listed(Department.hotels);
      final e = AccessEdit.open(readAccess(m));
      expect(e.person.fineOn(FineRight.issueVoucher), isTrue);
      final (same, _) = saved(e.person, old: m);
      expect(same.perms['procurement.manage'], isTrue);
      pressStep(e, 'fine bookings.voucher');
      final (less, _) = saved(e.person, old: m);
      expect(less.perms.containsKey('procurement.manage'), isFalse);
      expect(less.perms.containsKey('vouchers.issue'), isFalse);
    });

    test('leads to look at only stay so beside the Accounts desk', () {
      final p = pressed('all sales, flip acc desk, fine leads.work').person;
      final (m, _) = saved(p);
      expect(m.perms[AccessOption.workLeads.id], isFalse);
      expect(screensIn(m), contains('Website Leads'));
      expect(readAccess(m).fineOn(FineRight.workLeads), isFalse);
      // Taken away, they are gone from the menu, although the desk keeps the
      // right to a customer's details.
      final (none, _) = saved(
        pressed('all sales, flip acc desk, flip sales leads').person,
      );
      expect(holds(none, AccessOption.leads), isTrue);
      expect(screensIn(none), isNot(contains('Website Leads')));
      expect(readAccess(none).has(AccessSwitch.leads), isFalse);
    });
  });
}
