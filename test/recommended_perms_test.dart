import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/permissions.dart';

void main() {
  test('staff get the department defaults, nothing from another desk', () {
    final p = recommendedPerms(Department.accounts, StaffRole.staff.id);
    expect(p, kDepartmentDefaults[Department.accounts]);
    expect(p.any((x) => x.startsWith('bookings.')), isFalse);
    expect(p.contains('crm.create'), isFalse);
  });

  test('a department admin runs its own areas and its users, and only reads '
      'what the department only reads', () {
    final p = recommendedPerms(Department.accounts, StaffRole.deptAdmin.id);
    expect(p, containsAll(['accounts.view', 'accounts.post', 'invoices.edit',
      'users.create', 'users.resetPassword']));
    expect(p.where((x) => x.startsWith('crm.')), ['crm.view']);
    expect(p.any((x) => x.startsWith('bookings.')), isFalse);
    expect(p.any((x) => x.startsWith('packages.')), isFalse);
    final sales = recommendedPerms(Department.sales, StaffRole.deptAdmin.id);
    expect(sales, containsAll(['crm.delete', 'bookings.approve']));
    expect(sales.any((x) => x.startsWith('accounts.')), isFalse);
  });

  test('every recommended permission is one the catalogue knows', () {
    final known = {
      for (final m in kPermCatalog)
        for (final a in m.actions) '${m.id}.${a.$1}',
    };
    for (final d in Department.values) {
      for (final r in StaffRole.values) {
        expect(known.containsAll(recommendedPerms(d, r.id)), isTrue,
            reason: '${d.id} ${r.id}');
      }
    }
  });
}
