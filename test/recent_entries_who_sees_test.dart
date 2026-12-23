// "Do all users of Accounts & Finance see the recent entries?" (owner, 23 Dec
// 2026). Every login of Accounts on the real Posting Center, with the finance
// rights the console works out for it (finPermsProvider), on a laptop and on a
// phone: whoever may post sees the card, and sees at one look what was posted
// last, whether the card stands open or closed. Whoever may not post reads why.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'console_windows.dart' show key, settle, wordsOf;
import 'support/console_look.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _email = 'nida@example.test';

StaffMember _staff(
  Department dept, {
  String role = 'staff',
  Map<String, bool> perms = const {},
}) => StaffMember(
  email: _email,
  name: 'Nida Akram',
  department: dept,
  role: role,
  perms: perms,
  enabled: true,
);

/// The record of Finance Users for a profile, as that screen saves it.
FinanceUser _profile(String id) {
  final perms = FinanceUser.rolePresets[id]!.$2;
  return FinanceUser(
    email: _email,
    role: id,
    admin: perms.contains('*'),
    perms: {
      for (final p in perms)
        if (p != '*') p: true,
    },
  );
}

final _accounts = _staff(Department.accounts);

/// Every login of Accounts, and whether it sees the card.
final _logins = <String, (StaffMember, FinanceUser?, bool)>{
  'CEO': (_staff(Department.superAdmin, role: 'systemAdmin'), null, true),
  'Accounts Manager': (
    _staff(Department.accounts, role: 'deptAdmin'),
    null,
    true,
  ),
  'Accounts, no record in Finance Users': (_accounts, null, true),
  for (final p in FinanceUser.rolePresets.entries)
    'Accounts, ${p.value.$1}': (
      _accounts,
      _profile(p.key),
      !const {'viewOnly', 'custom'}.contains(p.key),
    ),
  'Sales, ticked "work as Accounts"': (
    _staff(
      Department.sales,
      perms: const {'accounts.desk': true, 'accounts.view': true},
    ),
    null,
    true,
  ),
  'Operations, ticked "work as Accounts", View Only': (
    _staff(
      Department.operations,
      perms: const {'accounts.desk': true, 'accounts.view': true},
    ),
    _profile('viewOnly'),
    false,
  ),
  'Sales': (_staff(Department.sales), null, false),
};

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });
  setUp(() async {
    await seedExample();
    await payExample();
  });

  for (final MapEntry(key: who, value: (me, record, sees)) in _logins.entries) {
    for (final (where, size) in [
      ('laptop', const Size(1366, 768)),
      ('phone', const Size(390, 844)),
      // Windows at 125 %, under the browser's own bars: the card is closed.
      if (who == 'Accounts, Accountant')
        ('small laptop', const Size(1093, 520)),
    ]) {
      testWidgets(
        '$who, $where: ${sees ? 'the card is there and says what '
                  'was posted last' : 'may not post, and reads why'}',
        (t) async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          await FakeServer().run(() async {
            await t.pumpWidget(
              ProviderScope(
                overrides: [
                  staffSelfProvider.overrideWith((ref) => Stream.value(me)),
                  financeUsersProvider.overrideWith(
                    (ref) => Stream.value([?record]),
                  ),
                  finTxnsProvider.overrideWith((ref) => store.live(txns)),
                  partiesProvider.overrideWith(
                    (ref) => Stream.value(const [alNoor]),
                  ),
                  invoicesProvider.overrideWith(
                    (ref) => store.live(
                      () => [
                        for (final e in store.col('invoices'))
                          inv(e.key.split('/').last),
                      ],
                    ),
                  ),
                  adminRepoProvider.overrideWithValue(repo),
                ],
                child: MaterialApp(
                  theme: AppTheme.console,
                  builder: consoleLookBuilder,
                  home: const Scaffold(body: PostingCenterScreen()),
                ),
              ),
            );
            await settle(t);
            final card = key('posting-recent-entries');
            if (sees) {
              expect(card, findsOneWidget);
              // The payment that came last, by its number.
              expect(wordsOf(t, card), contains(kNoorPaid));
            } else {
              expect(card, findsNothing);
              expect(find.text('Accounts Admin only'), findsOneWidget);
            }
            await t.pump(const Duration(seconds: 30));
            await t.pumpWidget(const SizedBox());
          });
        },
      );
    }
  }
}
