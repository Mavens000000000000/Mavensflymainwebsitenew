// The one rule of who is shown Accounts & Finance (showsFinance): Accounts,
// by department or by the CEO's tick, and the CEO. The Manager is not
// Accounts, however much his role may do elsewhere: `staffCan` says yes to
// him for every new key, which is why the rule does not ask it.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_access.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart'
    show mayPostReceipts;
import 'package:mavensfly/features/admin/invoice_posting_queue.dart'
    show canPostLedger;

StaffMember _member(
  Department d, {
  String role = 'staff',
  Map<String, bool> perms = const {},
  bool enabled = true,
}) => StaffMember(
  email: 'a@example.test',
  name: 'A',
  department: d,
  role: role,
  perms: perms,
  enabled: enabled,
);

void main() {
  test('every login: Accounts and the CEO, and nobody else', () {
    for (final option in FinanceOption.values) {
      bool sees(StaffMember? m) => showsFinance(m, option);
      for (final d in Department.values) {
        final desk = d == Department.accounts || d == Department.superAdmin;
        for (final role in ['staff', 'deptAdmin', 'systemAdmin']) {
          expect(
            sees(_member(d, role: role)),
            desk,
            reason: '$d $role $option',
          );
          expect(
            sees(_member(d, role: role, perms: const {'accounts.desk': true})),
            isTrue,
            reason: '$d $role with the tick, $option',
          );
        }
        expect(
          sees(_member(d, enabled: false)),
          isFalse,
          reason: '$d switched off',
        );
      }
      // Ticks of the ledger alone do not make a desk.
      expect(
        sees(
          _member(
            Department.sales,
            perms: const {
              'accounts.view': true,
              'accounts.post': true,
              'accounts.reports': true,
            },
          ),
        ),
        isFalse,
      );
      expect(sees(null), isFalse, reason: 'not loaded yet');
    }
  });

  test('the ledger\'s own questions are the same rule', () {
    for (final m in [
      null,
      _member(Department.sales),
      _member(Department.sales, role: 'systemAdmin'),
      _member(Department.sales, perms: const {'accounts.desk': true}),
      _member(Department.accounts),
      _member(Department.superAdmin),
    ]) {
      expect(canPostLedger(m), showsFinance(m, FinanceOption.post));
      expect(mayPostReceipts(m), showsFinance(m, FinanceOption.post));
    }
  });

  test('the parts carry the names of the permissions module', () {
    expect(
      {for (final o in FinanceOption.values) o.name: o.id},
      {
        'desk': 'accounts.desk',
        'post': 'accounts.post',
        'postSheets': 'posting.post',
        'totals': 'invoices.totals',
      },
    );
  });
}
