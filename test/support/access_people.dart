/// Made-up people for the tests of the Permissions module: a few words for
/// every press on the page, and what Save makes of them.
library;

import 'package:mavensfly/data/models/access_model.dart';
import 'package:mavensfly/data/models/access_options.dart';
import 'package:mavensfly/data/models/access_record.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/permissions.dart';

const sanaForm = StaffMember(
  email: 'sana@example.test',
  name: 'Sana Sample',
  department: Department.sales,
);

AccessSwitch switchOf(String id) =>
    AccessSwitch.values.firstWhere((o) => o.id == id);

/// One press, in the words of fixtures/access-expected.json: "all sales",
/// "none ops", "flip acc vendors", "desk hotel", "role manager", "usual",
/// "fine costs.enter".
void pressStep(AccessEdit e, String step) {
  final [what, ...rest] = step.split(' ');
  switch (what) {
    case 'all' || 'none':
      e.pressCard(AccessCard.values.byName(rest[0]), all: what == 'all');
    case 'flip':
      e.press(AccessCard.values.byName(rest[0]), switchOf(rest[1]));
    case 'desk':
      final desk = AccessDesk.values.byName(rest[0]);
      if (e.person.desk == desk && e.person.given.contains(AccessCard.ops)) {
        // The page passes over the chosen desk; the table presses it again.
        e.person.setDesk(desk);
      } else {
        e.chooseDesk(desk);
      }
    case 'role':
      e.chooseRole(
        rest[0] == 'manager' ? StaffRole.systemAdmin : StaffRole.byId(rest[0]),
      );
    case 'fine':
      e.pressFine(FineRight.values.firstWhere((f) => f.id == rest[0]));
    case 'usual':
      e.backToUsual();
    default:
      throw ArgumentError(step);
  }
}

/// A new user after these presses: "all sales, flip acc vendors".
AccessEdit pressed(String steps, {AccessEdit? on}) {
  final e = on ?? AccessEdit.create(name: 'Sana Sample');
  for (final s in steps.split(', ')) {
    if (s.isNotEmpty) pressStep(e, s);
  }
  return e;
}

/// The staff record after every step of one Save.
StaffMember savedStaff(AccessSave s) => s.costs == null
    ? s.staff
    : StaffMember.fromMap(s.staff.email, {
        ...s.staff.toMap(),
        'costAccess': {'custom': true, ...s.costs!},
      });

/// [p] saved over [old]: the staff record and the finance record beside it.
(StaffMember, FinanceUser?) saved(
  AccessPerson p, {
  StaffMember? old,
  FinanceUser? finance,
}) {
  final s = saveOf(
    form: old ?? sanaForm,
    person: p,
    old: old,
    oldFinance: finance,
  );
  return (savedStaff(s), s.finance ?? finance);
}

/// The lines of a login's menu behind one door: "SALES | Website Leads".
List<String> menuLines(StaffMember m, AccessDoor door) => [
  for (final g in menuOf(m, door))
    for (final e in g.entries) '${g.heading} | ${e.label}',
];

/// Every screen a login has, behind whatever door.
Set<String> screensIn(StaffMember m) => {
  for (final d in doorsOf(m))
    for (final g in menuOf(m, d))
      for (final e in g.entries) e.label,
};

/// The rights a login has, by the one question.
Set<String> rightsOf(StaffMember m) => {
  for (final o in AccessOption.values)
    if (holds(m, o)) o.id,
};
