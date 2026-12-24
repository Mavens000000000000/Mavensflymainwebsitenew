/// How a staff record becomes the person on the CEO's page, and what one
/// press on Save writes.
///
/// Three promises, held by test/access_record_test.dart:
///  - opened and saved without a change, nobody loses a screen, and nobody
///    gets a right that the page did not show as given;
///  - what the page says, the menu shows and [holds] answers is one thing,
///    and a saved person opened again is the same person;
///  - whatever breaks off between the writes, nothing is open that was
///    neither open before nor chosen now.
///
/// A record the module saved carries the mark `access.v2` and every right by
/// name. One saved before it is read as the person works today
/// ([holds]); going live writes to no record at all.
library;

import 'access_model.dart';
import 'access_options.dart';
import 'cms_models.dart';
import 'finance_models.dart';
import 'permissions.dart';

/// The rights over other logins: with the role Department Admin, or by name
/// for whoever has them without it.
const _loginKeys = [
  'users.view',
  'users.create',
  'users.edit',
  'users.suspend',
  'users.resetPassword',
];

/// Asked by no screen, no route and no rule: they fall away at a save.
const _deadKeys = {
  'crm.assign',
  'crm.delete',
  'invoices.delete',
  'invoices.export',
  'vouchers.view',
  'accounts.approve',
  'bookings.approve',
  'packages.view',
  'packages.export',
  'content.view',
  'content.publish',
  'users.delete',
  'notifications.manage',
  'marketing.publish',
};

/// The keys that a switch or a finer right decides about.
final _ownKeys = {
  kAccessMark,
  'accounts.costing',
  for (final o in AccessSwitch.values)
    for (final g in o.gives) ...g.ticks,
  for (final f in FineRight.values)
    for (final g in f.gives) ...g.ticks,
};

const _costs = ['view', 'add', 'edit', 'approve', 'post'];

final _blankManager = AccessPerson(role: StaffRole.systemAdmin);

/// What makes more than looking of leads and of quotations.
const _looks = [FineRight.workLeads, FineRight.makeQuotes];

/// The finance record of somebody who is given the desk: the whole desk but
/// not approving, voiding or managing its users.
const _deskPerms = [
  'view',
  'post',
  'journal',
  'invoice',
  'reports',
  'export',
  'coa',
  'parties',
  'edit',
];

const _deskTicks = ['accounts.desk', 'accounts.view', 'accounts.post'];

AccessCard? _cardOf(String department) => switch (department) {
  'sales' => AccessCard.sales,
  'accounts' => AccessCard.acc,
  'digitalMarketing' => AccessCard.web,
  _ => AccessDesk.byDepartment(department) == null ? null : AccessCard.ops,
};

StaffMember _with(StaffMember m, Map<String, Object?> fields) =>
    StaffMember.fromMap(m.email, {...m.toMap(), ...fields});

// ─────────────────────────────── reading ────────────────────────────────

/// The person behind a staff record. [finance] is the login's finance
/// record, null when there is none: then the desk has full authority, as the
/// database reads it.
AccessPerson readAccess(StaffMember m, [FinanceUser? finance]) {
  final role = StaffRole.byId(m.role);
  if (isCeo(m)) return AccessPerson(name: m.name, role: role, ceo: true);
  final manager = role == StaffRole.systemAdmin;
  final marked = isMarked(m);
  final hasDesk = m.worksAccounts;
  // What the login has by itself: a suspended one reads like any other, and
  // what only comes with the desk of somebody outside Accounts is no press.
  // The desk's tick always brought two others along.
  final bare = _with(m, {
    'enabled': true,
    'perms': {
      ...m.perms,
      if (m.perms['accounts.desk'] == true)
        for (final k in _deskTicks) k: false,
    },
  });
  bool has(AccessOption o) => holds(bare, o);

  final home = _cardOf(m.departmentId);
  // Behind the mark only what was given counts, the main one too; Accounts
  // has no such key, it is the department or the desk.
  final given = {
    if (!manager && !marked && home != null) home,
    if (!manager && marked)
      for (final d in Department.values)
        if (d != Department.accounts && m.perms['dept.${d.id}'] == true)
          ?_cardOf(d.id),
  };
  var desk = AccessDesk.all;
  for (final d in AccessDesk.values) {
    if (marked
        ? m.perms['dept.${d.department}'] == true
        : m.departmentId == d.department) {
      desk = d;
    }
  }
  final p = AccessPerson(
    name: m.name,
    role: role,
    desk: manager ? AccessDesk.all : desk,
    setUp: marked || manager || m.perms.isNotEmpty,
    logins: role == StaffRole.staff && has(AccessOption.users),
    inHr: m.departmentId == Department.hr.id,
    unknownDepartment: !marked && m.unknownDepartment != null,
    given: given,
  );
  // Nobody knows what such a login is for: the CEO chooses.
  if (p.unknownDepartment && !manager) return p;
  final neverSetUp = !p.setUp && home != null;

  // The right to look at leads and quotations may be there for another
  // reason: a customer's details for Accounts, confirmed quotations for
  // Operations. Then only its work says that the screen was given, behind
  // the mark by name, a yes or a no; on a record of today whoever stands
  // behind the Sales door looks at both as a matter of course.
  final sells =
      given.contains(AccessCard.sales) ||
      (given.contains(AccessCard.ops) && desk != AccessDesk.all) ||
      (!marked && home == null);
  final allDesks =
      given.contains(AccessCard.ops) &&
      desk == AccessDesk.all &&
      !given.contains(AccessCard.sales);
  bool shown(AccessOption look, AccessOption work, bool otherReason) =>
      has(look) &&
      (has(work) ||
          (marked ? !otherReason || m.perms.containsKey(work.id) : sells));
  final on = <AccessSwitch>{
    for (final o in AccessSwitch.values)
      if (o.gives.isNotEmpty && has(o.gives.first)) o,
  };
  void keep(AccessSwitch o, bool yes) => yes ? on.add(o) : on.remove(o);
  if (manager) on.removeWhere((o) => !AccessCard.acc.holds(o));
  keep(AccessSwitch.desk, hasDesk);
  keep(
    AccessSwitch.approving,
    hasDesk && (finance == null || finance.can('void')),
  );
  // Approving and posting a cost work with the desk only.
  keep(
    AccessSwitch.costs,
    (hasDesk ? _costs : const ['view', 'add', 'edit']).any(
      (a) => canCost(_on(m), a),
    ),
  );
  if (manager) {
    // With the role, not by a press.
    on.remove(AccessSwitch.invoice);
    // By name, though the role carries them in Accounts.
    keep(AccessSwitch.mreports, _named(m, AccessOption.moneyReports.id));
  } else {
    keep(
      AccessSwitch.leads,
      shown(AccessOption.leads, AccessOption.workLeads, hasDesk),
    );
    keep(
      AccessSwitch.quotes,
      shown(
        AccessOption.quotations,
        AccessOption.makeQuotations,
        hasDesk || allDesks,
      ),
    );
    keep(
      AccessSwitch.rates,
      FineRight.values.any(
        (f) => f.of == AccessSwitch.rates && has(f.gives.first),
      ),
    );
    if (!marked) {
      keep(AccessSwitch.insights, on.contains(AccessSwitch.insights) && sells);
      keep(
        AccessSwitch.invoices,
        on.contains(AccessSwitch.invoices) && home != AccessCard.acc,
      );
      // No menu of the Website door has Reports.
      keep(
        AccessSwitch.reports,
        on.contains(AccessSwitch.reports) && home != AccessCard.web,
      );
      keep(
        AccessSwitch.seats,
        on.contains(AccessSwitch.seats) && home == AccessCard.web,
      );
    }
  }
  // The department Accounts, or the desk with nothing of Accounts missing.
  if (hasDesk &&
      !manager &&
      (home == AccessCard.acc ||
          AccessCard.acc.switches.every(
            (o) =>
                on.contains(o) ||
                (o.gives.isNotEmpty && holds(_on(m), o.gives.first)),
          ))) {
    p.given.add(AccessCard.acc);
  }

  if (neverSetUp) {
    // The usual of the department and the role; only the costs and the
    // finance record can say less.
    p.backToUsual();
    for (final o in const [AccessSwitch.costs, AccessSwitch.approving]) {
      on.contains(o)
          ? p.on[AccessCard.acc]!.add(o)
          : p.on[AccessCard.acc]!.remove(o);
    }
  } else {
    _place(p, on);
    if (!manager) _liftBrought(p, m, on, has);
    _markCame(
      p,
      // The module writes every cost by name; only before it that says that
      // the CEO gave them one by one.
      costsByName: !marked && _costs.any((a) => m.costAccess[a] == true),
    );
  }

  // The finer rights, where they differ from the usual.
  for (final MapEntry(key: o, value: h) in p.held.entries) {
    for (final f in FineRight.values) {
      if (f.of != o || (h.by == HeldBy.role && f != FineRight.totals)) continue;
      final right = f.gives.first;
      if (neverSetUp && right.cost.isEmpty) continue;
      final yes = right.cost.isNotEmpty
          ? canCost(_on(m), right.cost)
          : holds(_on(m), right) ||
                // The old key of the Procurement Desk issues them too.
                (f == FineRight.issueVoucher &&
                    !marked &&
                    staffCan(bare, 'procurement.manage'));
      if (yes != p.fineOn(f)) p.fine[f] = yes;
    }
  }
  if (manager) {
    // What he had before is not on the record: the usual of his department.
    p.before = AccessPerson(
      name: m.name,
      desk: desk,
      inHr: p.inHr,
      given: [?home],
    ).usual..readDepartment(m.departmentId);
  }
  if (m.unknownDepartment == null) p.readDepartment(m.departmentId);
  return p;
}

StaffMember _on(StaffMember m) => switchedOn(m);

/// What only stands there because another option opens it is no press.
void _liftBrought(
  AccessPerson p,
  StaffMember m,
  Set<AccessSwitch> on,
  bool Function(AccessOption) has,
) {
  void onlyThrough(AccessSwitch o, List<AccessSwitch> by) {
    if (by.any(on.contains) && !_isUsual(p, o)) _lift(p, o);
  }

  onlyThrough(AccessSwitch.invoices, const [
    AccessSwitch.invoice,
    AccessSwitch.pay,
  ]);
  onlyThrough(AccessSwitch.catalogue, const [AccessSwitch.rates]);
  onlyThrough(AccessSwitch.tickets, const [AccessSwitch.seats]);
  // One right, one switch: a desk that sells seats has it in its screen.
  if (!p.given.contains(AccessCard.web) &&
      p.given.contains(AccessCard.ops) &&
      const [AccessDesk.ticketing, AccessDesk.groups].contains(p.desk)) {
    _lift(p, AccessSwitch.seats);
  }
  if (!m.worksAccounts) return;
  final outside = _cardOf(m.departmentId) != AccessCard.acc;
  for (final o in kDeskBrings) {
    // Outside Accounts, before the module: his own, with or without it.
    final own = outside && !isMarked(m) && has(o.gives.first);
    // Given by itself: its work says so, a yes, or behind the mark a no.
    final quotes =
        o == AccessSwitch.quotes &&
        (has(AccessOption.makeQuotations) ||
            (isMarked(m) &&
                m.perms.containsKey(AccessOption.makeQuotations.id)));
    if (!own && !quotes && !_isUsual(p, o)) _lift(p, o);
  }
  p.apart.addAll([
    for (final o in const [AccessSwitch.invoice, ...kDeskBrings])
      // The catalogue opens with the ledger, whatever the list says.
      if (o != AccessSwitch.catalogue && !holds(_on(m), o.gives.first)) o,
  ]);
}

/// Is [o] in the usual of a department that was given? Then it stands there
/// as a switch, whatever else opens it.
bool _isUsual(AccessPerson p, AccessSwitch o) =>
    (p.given.contains(AccessCard.sales) &&
        AccessCard.sales.switches.contains(o)) ||
    (p.given.contains(AccessCard.web) && AccessCard.web.switches.contains(o)) ||
    (p.given.contains(AccessCard.ops) &&
        (p.desk.usual.contains(o) ||
            (p.lends(AccessCard.ops)[AccessCard.sales]?.contains(o) ?? false)));

void _lift(AccessPerson p, AccessSwitch o) {
  for (final c in AccessCard.values) {
    p.on[c]!.remove(o);
  }
}

/// Puts every option into the card it stands in: a department that was
/// given first; else a card where an option of its own is on; else the
/// first card that has it.
void _place(AccessPerson p, Set<AccessSwitch> on) {
  List<AccessCard> cards(AccessSwitch o) => [
    for (final c in AccessCard.values)
      if (c.holds(o)) c,
  ];
  for (final o in on) {
    final homes = cards(o);
    final based = homes.where(p.given.contains).toList();
    if (based.isEmpty) {
      based.add(
        homes.firstWhere(
          (c) => on.any((x) => x != o && cards(x).length == 1 && c.holds(x)),
          orElse: () => homes.first,
        ),
      );
    }
    for (final c in based) {
      p.on[c]!.add(o);
    }
  }
}

/// What came along with a department, or with the desk, leaves with it.
/// Costs the CEO gave by name are his own decision and stay.
void _markCame(AccessPerson p, {required bool costsByName}) {
  for (final c in p.given) {
    for (final MapEntry(key: to, value: list) in p.lends(c).entries) {
      if (p.given.contains(to)) continue;
      for (final o in list) {
        if (p.on[to]!.contains(o)) p.came.add((to, o));
      }
    }
  }
  final acc = p.on[AccessCard.acc]!;
  if (!costsByName &&
      !p.given.contains(AccessCard.acc) &&
      acc.contains(AccessSwitch.desk) &&
      acc.contains(AccessSwitch.costs)) {
    p.came.add((AccessCard.acc, AccessSwitch.costs));
  }
}

/// More and less than the usual, for a row of the list. A record saved
/// before the module is compared with the usual of today, read the same way,
/// so that no row claims a change the CEO did not make.
AccessDiff listedDiff(StaffMember m, [FinanceUser? finance]) {
  final p = readAccess(m, finance);
  if (isMarked(m) || !p.setUp || p.ceo || (p.given.isEmpty && !p.isManager)) {
    return p.diff;
  }
  final today = readAccess(
    StaffMember(
      email: m.email,
      name: m.name,
      department: m.department,
      role: m.role,
      permsConfigured: true,
      perms: p.isManager
          ? const {}
          : {for (final k in recommendedPerms(m.department, m.role)) k: true},
    ),
  );
  final d = p.against(today);
  return AccessDiff(
    more: d.more,
    less: d.less,
    fine: [
      for (final f in FineRight.values)
        if (p.has(f.of) && today.has(f.of) && p.fineOn(f) != today.fineOn(f)) f,
    ].length,
  );
}

/// Does somebody outside Accounts work as Accounts, and has the CEO not
/// answered yet: Keep or Take away? The mark on the record is the answer.
bool needsFinanceAnswer(StaffMember m) =>
    !isCeo(m) &&
    !isMarked(m) &&
    m.enabled &&
    m.departmentId != Department.accounts.id &&
    (m.worksAccounts ||
        (m.role == StaffRole.systemAdmin.id &&
            holds(m, AccessOption.postSheets)));

// ─────────────────────────────── writing ────────────────────────────────

/// What one press on Save writes, in this order.
class AccessSave {
  const AccessSave({
    required this.staff,
    this.finance,
    this.costs,
    this.newLogin = false,
  });

  /// 1. `staff/{login}`, a full `set`, in ONE batch with [finance]. Its cost
  /// switches stand as they were: they have a route of their own.
  final StaffMember staff;

  /// `financeUsers/{login}`; null: leave it alone.
  final FinanceUser? finance;

  /// 2. The five cost switches as chosen, through the route that keeps who
  /// changed them (setCostAccess); null: not touched.
  final Map<String, bool>? costs;

  /// 3. The temporary password, for a new login.
  final bool newLogin;
}

/// One press on Save.
///
/// [form] carries everything that is no right (name, mobile, active, the
/// member's own settings); for somebody in the list it must be built from
/// the record as it was read. [old] and [oldFinance] are what stands in the
/// database, null for a new login. [byCeo]: only he writes rights; saved by
/// anybody else they go back exactly as they were read, and a new login
/// starts with an empty list, the usual of its department. His own row has
/// no rights to write. [keep] is the answer "Keep": it names the rights and
/// leaves the finance record alone.
AccessSave saveOf({
  required StaffMember form,
  required AccessPerson person,
  StaffMember? old,
  FinanceUser? oldFinance,
  bool byCeo = true,
  bool keep = false,
}) {
  if (!byCeo || person.ceo) {
    return AccessSave(
      staff: _with(form, {
        'department': old?.departmentId ?? person.mainDepartment,
        'role': old?.role ?? StaffRole.staff.id,
        'perms': old?.perms ?? const <String, bool>{},
        'permsConfigured': old?.permsConfigured ?? true,
        'costAccess': old?.costAccess ?? const <String, bool>{},
      }),
      newLogin: old == null,
    );
  }
  final was = old == null ? null : readAccess(old, oldFinance);
  final before = _costsIn(old), after = _costsOf(person);
  return AccessSave(
    staff: _with(form, {
      'department': person.mainDepartment,
      'role': person.role.id,
      'perms': _permsOf(person, old, was),
      'permsConfigured': true,
      // By name, as they stood: without `custom` the desk opens all five.
      'costAccess': {'custom': true, for (final a in before) a: true},
    }),
    finance: keep ? null : _financeOf(person, was, form.email, oldFinance),
    costs: _sameCosts(before, after) ? null : {for (final a in after) a: true},
    newLogin: old == null,
  );
}

Set<String> _costsIn(StaffMember? old) => {
  for (final a in _costs)
    if (old != null && canCost(_on(old), a)) a,
};

Set<String> _costsOf(AccessPerson p) => {
  for (final f in FineRight.values)
    if (f.of == AccessSwitch.costs && p.finelyHas(f)) f.gives.first.cost,
};

/// The map of ticks, replaced as a whole: every right by name. Only true
/// ones, but for the two of [_looks].
Map<String, bool> _permsOf(
  AccessPerson p,
  StaffMember? old,
  AccessPerson? was,
) {
  final held = p.held;
  final hasDesk = held.containsKey(AccessSwitch.desk);
  final main = p.mainDepartment;
  final out = {..._carried(p, old), kAccessMark: true};
  void give(Iterable<String> keys) =>
      out.addAll({for (final k in keys) k: true});
  bool had(String key) => old != null && _named(old, key);
  give(['notifications.view']);
  if (!p.isManager) {
    give([
      for (final c in p.given)
        if (c != AccessCard.acc)
          'dept.${switch (c) {
            AccessCard.sales => 'sales',
            AccessCard.web => 'digitalMarketing',
            _ => p.desk.department,
          }}',
    ]);
  }
  for (final MapEntry(key: o, value: h) in held.entries) {
    for (final g in o.gives) {
      // The department says it already.
      if (g == AccessOption.accountsDesk && main == 'accounts') continue;
      // Whoever has worked as Accounts without it goes on without: a
      // customer's details, or a screen of its own switch.
      if (o == AccessSwitch.desk && g == AccessOption.leads
          ? (was?.has(o) ?? false) && !had(g.id)
          : p.apart.any((x) => !held.containsKey(x) && x.gives.first == g)) {
        continue;
      }
      give(g.ticks);
    }
    for (final f in FineRight.values) {
      if (f.of != o || o == AccessSwitch.costs) continue;
      // The role carries it whatever is written: the usual of a single
      // option, and what stands there already.
      final byRole = h.by == HeldBy.role && f != FineRight.totals;
      final yes = byRole
          ? p.fineUsual(f) ||
                _blankManager.fineUsual(f) ||
                f.gives.first.ticks.any((k) => old?.perms[k] == true)
          : p.fineOn(f);
      if (yes) give(f.gives.first.ticks);
      // What goes with it stays as it was while nobody moved it.
      final moved = byRole || was == null || was.finelyHas(f) != p.finelyHas(f);
      for (final g in f.gives.skip(1)) {
        if (moved ? yes : holds(_on(old!), g)) give(g.ticks);
      }
      // The vendor's name goes through a list this key opens.
      if (yes && f == FineRight.addVendorName) give(['procurement.view']);
      // The desk carries the right to look by itself, so a screen that was
      // given only to look at says no to its work by name.
      if (!yes && h.by == HeldBy.press && _looks.contains(f) && hasDesk) {
        out[f.gives.first.id] = false;
      }
    }
  }
  if (!p.isManager && p.given.contains(AccessCard.ops)) {
    // No switch, and still something opens with them: a card of the
    // dashboard, and the confirmed quotations inside Booking CRM.
    final sameDesk =
        was != null && was.given.contains(AccessCard.ops) && was.desk == p.desk;
    void silent(String key) {
      if (!sameDesk || had(key)) give([key]);
    }

    if (const [
      AccessDesk.all,
      AccessDesk.hotel,
      AccessDesk.transport,
      AccessDesk.ticketing,
    ].contains(p.desk)) {
      silent('procurement.view');
    }
    if (p.desk == AccessDesk.all && !p.given.contains(AccessCard.sales)) {
      silent(AccessOption.quotations.id);
    }
  }
  // Opens the screen Service Costing: with all five costs, once they are
  // given; else it stays as it was.
  final costs = _costsOf(p);
  if (hasDesk &&
      costs.isNotEmpty &&
      (_sameCosts(costs, _costsIn(old))
          ? had(AccessOption.allCosts.id)
          : costs.length == 5)) {
    give(AccessOption.allCosts.ticks);
  }
  // With the role, but for one of them the CEO took away long ago.
  final kept = p.role == StaffRole.deptAdmin
      ? old == null || old.role != p.role.id || !(was?.setUp ?? false)
            ? _loginKeys
            : _loginKeys.where(had)
      : p.logins && p.role == StaffRole.staff
      ? _loginKeys.where((k) => old == null || had(k))
      : const <String>[];
  give(kept);
  return out;
}

/// An old key as the console reads it today; behind the mark by name only.
bool _named(StaffMember m, String key) =>
    isMarked(m) ? m.perms[key] == true : staffCan(_on(m), key);

bool _sameCosts(Set<String> a, Set<String> b) =>
    a.length == b.length && b.containsAll(a);

/// Ticks no switch decides about and that still open something: they stay.
Map<String, bool> _carried(AccessPerson p, StaffMember? old) {
  if (old == null) return {};
  final out = {
    for (final MapEntry(:key, :value) in old.perms.entries)
      if (value &&
          !key.startsWith('dept.') &&
          !_loginKeys.contains(key) &&
          !_ownKeys.contains(key) &&
          !_deadKeys.contains(key))
        key: true,
  };
  // It issues service vouchers too: with that right off the switch would
  // lie.
  if (!p.isManager && !p.finelyHas(FineRight.issueVoucher)) {
    out.remove('procurement.manage');
  }
  // What a department had as its usual leaves with the department.
  List<String> usualOf(Iterable<String> ids) => [
    for (final d in Department.values)
      if (ids.contains(d.id)) ...?kDepartmentDefaults[d],
  ];
  final now = {
    if (p.isManager) p.mainDepartment,
    for (final c in p.given)
      switch (c) {
        AccessCard.sales => 'sales',
        AccessCard.ops => p.desk.department,
        AccessCard.acc => 'accounts',
        AccessCard.web => 'digitalMarketing',
      },
  };
  // Behind the mark the main one alone is only where the record is saved.
  final gone = departmentsOf(old).where(
    (d) =>
        !now.contains(d) &&
        (!isMarked(old) || d == 'accounts' || old.perms['dept.$d'] == true),
  );
  final still = usualOf(now);
  for (final k in usualOf(gone)) {
    if (!still.contains(k)) out.remove(k);
  }
  return out;
}

/// The finance record beside the desk. One that is there keeps everything
/// the page does not show; approving and costs follow a switch that was
/// moved. Null: nothing to write.
FinanceUser? _financeOf(
  AccessPerson p,
  AccessPerson? was,
  String email,
  FinanceUser? old,
) {
  FinanceUser record(Map<String, bool> perms, {bool enabled = true}) =>
      FinanceUser(email: email, perms: perms, enabled: enabled);
  if (!p.has(AccessSwitch.desk)) {
    // Without the desk it opens nothing; it is closed as the desk goes.
    return old == null ||
            !old.enabled ||
            !(was?.has(AccessSwitch.desk) ?? false)
        ? null
        : FinanceUser(
            email: email,
            admin: old.admin,
            role: old.role,
            perms: old.perms,
            enabled: false,
          );
  }
  final approves = p.has(AccessSwitch.approving);
  final costs = p.has(AccessSwitch.costs);
  final fresh = {
    for (final k in _deskPerms) k: true,
    if (costs) ...{'costingView': true, 'costing': true},
    if (approves) ...{'approve': true, 'void': true},
  };
  // Given now: never what an old record happens to say.
  if (was == null || !was.has(AccessSwitch.desk)) return record(fresh);
  final moved = {
    if (approves != was.has(AccessSwitch.approving)) ...{
      'approve': approves,
      'void': approves,
    },
    if (costs != was.has(AccessSwitch.costs)) ...{
      'costingView': costs,
      'costing': costs,
    },
  };
  // No record is full authority: one is written as soon as something of it
  // is taken away.
  if (old == null) {
    return moved.values.contains(false) ? record(fresh) : null;
  }
  if (moved.entries.every((e) => old.can(e.key) == e.value)) return null;
  return record({
    if (old.admin)
      for (final k in _deskPerms) k: true,
    if (old.admin) ...{
      'approve': true,
      'void': true,
      'costingView': true,
      'costing': true,
    },
    ...old.perms,
    ...moved,
  }, enabled: old.enabled);
}

// ─────────────────────────────── preview ────────────────────────────────

/// One door of a person's menu.
class MenuDoor {
  const MenuDoor(this.door, this.groups);
  final AccessDoor door;
  final List<MenuGroup> groups;
}

/// The menu a person will have after Save, door by door, the first one is
/// where the person works. Empty while nothing is given.
class AccessPreview {
  const AccessPreview(this.doors);
  final List<MenuDoor> doors;

  /// Different screens over all doors.
  int get count => {
    for (final d in doors)
      for (final g in d.groups)
        for (final e in g.entries) e.screen,
  }.length;
}

/// What the person will really get: [menuOf], asked about the record that
/// Save would write over [old]. What is more than the usual is marked.
/// [byCeo] as in [saveOf].
AccessPreview previewOf(
  AccessPerson person, {
  StaffMember? old,
  bool byCeo = true,
}) {
  if (!person.opensSomething) return const AccessPreview([]);
  StaffMember saved(AccessPerson p, StaffMember? old, {bool byCeo = true}) {
    final s = saveOf(
      form:
          old ??
          StaffMember(email: '', name: p.name, department: Department.sales),
      person: p,
      old: old,
      byCeo: byCeo,
    );
    return switchedOn(
      s.costs == null
          ? s.staff
          : _with(s.staff, {
              'costAccess': {'custom': true, ...?s.costs},
            }),
    );
  }

  final me = saved(person, old, byCeo: byCeo);
  final usual = person.ceo || (person.given.isEmpty && !person.isManager)
      ? null
      : screensOf(saved(person.usual, null));
  bool added(MenuEntry e) {
    final u = usual?[e.screen];
    return usual != null &&
        (u == null ||
            e.parts.any((p) => !u.parts.any((q) => q.text == p.text)));
  }

  return AccessPreview([
    for (final d in doorsOf(me))
      MenuDoor(d, [
        for (final g in menuOf(me, d))
          MenuGroup(g.heading, [
            for (final e in g.entries)
              MenuEntry(
                e.screen,
                label: e.label,
                by: e.by,
                parts: e.parts,
                added: added(e),
              ),
          ]),
      ]),
  ]);
}
