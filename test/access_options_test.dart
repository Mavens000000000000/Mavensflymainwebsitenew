/// The one list of options and the one question about them.
///
/// The server's half stands in functions/access.js. Both answer the same
/// table of logins, tool/rules/fixtures/access-holds.json, and
/// tool/rules/accessparity.test.mjs holds the two lists together.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/access_options.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/permissions.dart';

StaffMember _login(
  Department department, {
  String role = 'staff',
  Map<String, bool> perms = const {},
  Map<String, bool> costs = const {},
  bool enabled = true,
}) => StaffMember(
  email: 'somebody@example.test',
  name: 'Some Body',
  department: department,
  role: role,
  perms: perms,
  costAccess: costs,
  enabled: enabled,
);

void main() {
  group('The table both sides read', () {
    final table =
        jsonDecode(
              File('tool/rules/fixtures/access-holds.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final codes = Map<String, String>.from(table['codes'] as Map);

    test('every code of it is an option of the list', () {
      expect([
        for (final o in AccessOption.values) o.id,
      ], containsAll(codes.values));
    });

    for (final row in table['rows'] as List) {
      test('${row['who']}', () {
        final record = row['staff'] as Map?;
        final me = row['owner'] == true
            ? _login(Department.superAdmin)
            : record == null
            ? null
            : StaffMember.fromMap(
                'somebody@example.test',
                Map<String, dynamic>.from(record),
              );
        expect([
          for (final MapEntry(:key, :value) in codes.entries)
            if (holds(me, AccessOption.values.firstWhere((o) => o.id == value)))
              key,
        ], '${row['gives']}'.split(' ').where((c) => c.isNotEmpty));
      });
    }
  });

  group('The list', () {
    final source = File(
      'lib/data/models/access_options.dart',
    ).readAsStringSync();

    test('holds every option once', () {
      final written = RegExp(
        r'static const \w+ = AccessOption\(',
      ).allMatches(source).length;
      expect(AccessOption.values, hasLength(written));
      expect({for (final o in AccessOption.values) o.id}, hasLength(written));
      final ticks = [for (final o in AccessOption.values) ...o.ticks];
      expect(ticks.toSet(), hasLength(ticks.length), reason: 'one box twice');
    });

    test('gives every right by a switch, but for these', () {
      final given = {
        for (final o in AccessSwitch.values) ...o.gives,
        for (final f in FineRight.values) ...f.gives,
      };
      expect({...AccessOption.values}.difference(given), {
        // With all five cost switches.
        AccessOption.allCosts,
        // With the role Department Admin.
        AccessOption.users,
        AccessOption.openLogins,
        AccessOption.setPasswords,
      });
    });

    test('knows for the old options the usual of today', () {
      for (final o in AccessOption.values.where((o) => !o.isNew)) {
        // The desk is the department itself; costs come with it.
        if (o == AccessOption.accountsDesk || o.cost.isNotEmpty) continue;
        for (final d in kDepartmentDefaults.keys) {
          expect(
            o.usual.contains(d.id),
            o.ticks.any(kDepartmentDefaults[d]!.contains),
            reason: '${o.id} in ${d.id}',
          );
        }
      }
    });

    test('refuses in words, never with a key', () {
      expect(
        refusalOf(const [AccessOption.vendorStatements]),
        'Your login does not have "Vendor statements". '
        'The CEO can give it in User Management.',
      );
      expect(
        refusalOf(const [
          AccessOption.receivePayment,
          AccessOption.seeCosts,
          AccessOption.everyAccount,
        ]),
        'Your login does not have "Receive a payment" or "Purchase costs" '
        'or "Statements of every account". '
        'The CEO can give it in User Management.',
      );
    });
  });

  group('The question', () {
    test('no login, or one that is switched off, holds nothing', () {
      for (final o in AccessOption.values) {
        expect(holds(null, o), isFalse);
        expect(
          holds(
            _login(Department.accounts, enabled: false, perms: {o.id: true}),
            o,
          ),
          isFalse,
          reason: o.id,
        );
      }
    });

    test('the Admin (Manager) never holds by his role what only the CEO '
        'gives', () {
      final manager = _login(Department.sales, role: 'systemAdmin');
      final marked = _login(
        Department.sales,
        role: 'systemAdmin',
        perms: {kAccessMark: true},
      );
      for (final o in const [
        AccessOption.accountsDesk,
        AccessOption.vendorStatements,
        AccessOption.profit,
        AccessOption.allCosts,
        AccessOption.moneyReports,
        AccessOption.invoiceTotals,
        AccessOption.seeCosts,
      ]) {
        expect(holds(manager, o), isFalse, reason: o.id);
      }
      // Behind the mark a new option is his by name only.
      expect(holds(manager, AccessOption.postSheets), isTrue);
      expect(holds(marked, AccessOption.postSheets), isFalse);
      expect(holds(marked, AccessOption.bookings), isTrue);
    });

    test('costs are the five switches, by name or with the desk', () {
      final desk = _login(Department.accounts);
      expect(holds(desk, AccessOption.seeCosts), isTrue);
      final one = _login(
        Department.accounts,
        costs: {'custom': true, 'add': true},
      );
      expect(holds(one, AccessOption.enterCosts), isTrue);
      expect(holds(one, AccessOption.seeCosts), isFalse);
    });

    test('a department counts behind the mark, Accounts by its desk only', () {
      final two = _login(
        Department.sales,
        perms: {
          kAccessMark: true,
          'dept.sales': true,
          'dept.hotels': true,
          'dept.accounts': true,
          'dept.superAdmin': true,
        },
      );
      expect(departmentsOf(two), ['sales', 'hotels']);
      expect(worksIn(two, 'hotels'), isTrue);
      expect(worksInAny(two, kOperationsDepartments), isTrue);
      expect(worksIn(two, 'accounts'), isFalse);
      // Without the mark a further department is not read at all.
      expect(
        departmentsOf(_login(Department.sales, perms: {'dept.hotels': true})),
        ['sales'],
      );
      expect(
        departmentsOf(_login(Department.sales, perms: {'accounts.desk': true})),
        ['sales', 'accounts'],
      );
      expect(departmentsOf(null), isEmpty);
    });

    test('nobody opens for himself, by a password, what the CEO gave', () {
      final manager = _login(Department.sales, role: 'systemAdmin');
      final plain = _login(Department.sales);
      final vendors = _login(
        Department.sales,
        perms: {
          kAccessMark: true,
          'statements.vendor': true,
          'accounts.profit': true,
        },
        // Switched off for now: whoever sets the password may switch it on.
        enabled: false,
      );
      expect(opensBeyond(manager, plain), isEmpty);
      expect(opensBeyond(manager, vendors), [
        '"Vendor statements"',
        '"Profit"',
      ]);
      expect(opensBeyond(_login(Department.superAdmin), vendors), isEmpty);
      // The desk stands for everything it carries.
      expect(opensBeyond(manager, _login(Department.accounts)), [
        '"Accounts desk"',
      ]);
    });
  });

  group('A department the console does not know', () {
    test('is kept as it is, and nobody\'s', () {
      final m = StaffMember.fromMap('somebody@example.test', const {
        'name': 'Some Body',
        'department': 'warehouse',
        'enabled': true,
      });
      expect(m.departmentId, 'warehouse');
      expect(m.toMap()['department'], 'warehouse');
      expect(departmentsOf(m), ['warehouse']);
      // Read as Umrah it would have had Booking CRM.
      expect(holds(m, AccessOption.bookings), isFalse);
      expect(holds(m, AccessOption.reports), isTrue);
    });

    test('and a record without one gets none by being saved', () {
      final m = StaffMember.fromMap('somebody@example.test', const {
        'name': 'Some Body',
        'enabled': true,
      });
      expect(m.departmentId, '');
      expect(m.toMap().containsKey('department'), isFalse);
      expect(departmentsOf(m), isEmpty);
    });

    test('a known one reads and writes as before', () {
      for (final d in Department.values) {
        final m = StaffMember.fromMap('a@example.test', {'department': d.id});
        expect(m.unknownDepartment, isNull);
        expect(m.department, d);
        expect(m.toMap()['department'], d.id);
      }
    });
  });
}
