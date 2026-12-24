// Who may void a payment (a review of 23 December 2026). An accountant who
// holds "Void entries" and is neither CEO nor manager pressed Void on a wrongly
// posted payment over three invoices, and it led nowhere: the payment's window
// had no Void, and none of its three entries had one. What he may do to a
// receipt on one invoice he may do to a payment over three: all of it, from
// its row under Recent 10 entries and from its window.
//
// The real Posting Center with the rights the console works out for each login
// (finPermsProvider), the real repository and the real writer over the
// in-memory database; the owner's own figures, made-up names.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/permissions.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

import 'console_windows.dart' show key, press, settle, windowSize, wordsOf;
import 'support/console_look.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _his = {kNoorA: 15252, kNoorB: 110880, kNoorC: 73868};
const _email = 'nida@example.test';

/// As the user editor saves a new member of [dept].
StaffMember _staff(Department dept, {List<String> also = const []}) =>
    StaffMember(
      email: _email,
      name: 'Nida Akram',
      department: dept,
      permsConfigured: true,
      perms: withPermPrerequisites({
        for (final p in [...recommendedPerms(dept, 'staff'), ...also]) p: true,
      }),
      enabled: true,
    );

FinanceUser _may(List<String> perms) => FinanceUser(
  email: _email,
  role: 'custom',
  perms: {for (final p in perms) p: true},
);

/// Each login that is neither CEO nor manager, and whether it may void.
final _logins = <String, (StaffMember, FinanceUser?, bool)>{
  'Accounts, no record in Finance Users': (
    _staff(Department.accounts),
    null,
    true,
  ),
  'Accounts, Custom with "Void entries"': (
    _staff(Department.accounts),
    _may(['view', 'post', 'void']),
    true,
  ),
  'Sales, ticked "work as Accounts"': (
    _staff(Department.sales, also: const ['accounts.desk']),
    null,
    true,
  ),
  'Accounts, Custom without "Void entries"': (
    _staff(Department.accounts),
    _may(['view', 'post']),
    false,
  ),
};

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });
  setUp(() async {
    await seedExample(first: 15252);
    await payExample(on: _his);
  });

  Widget postingCenter(StaffMember me, FinanceUser? record) => ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      financeUsersProvider.overrideWith((ref) => Stream.value([?record])),
      invoicesProvider.overrideWith(
        (ref) => store.live(
          () => [
            for (final e in store.col('invoices')) inv(e.key.split('/').last),
          ],
        ),
      ),
      finTxnsProvider.overrideWith((ref) => store.live(txns)),
      partiesProvider.overrideWith((ref) => Stream.value(const [alNoor])),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      adminRepoProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      theme: AppTheme.console,
      builder: consoleLookBuilder,
      scaffoldMessengerKey: rootMessengerKey,
      navigatorKey: rootNavigatorKey,
      home: const Scaffold(body: PostingCenterScreen()),
    ),
  );

  Set<bool> voided() => {
    for (final t in txns())
      if (t.voucher == VoucherType.receipt) t.voided,
  };
  List<num> paid() => [for (final n in _his.keys) noorInvoice(n).paidPkr];

  for (final MapEntry(key: who, value: (me, record, may)) in _logins.entries) {
    for (final from in ['its row', 'its window']) {
      testWidgets('$who ${may ? 'voids' : 'may not void'} the payment of '
          'Rs 200,000 from $from${may ? ', all three parts of it' : ''}', (
        t,
      ) async {
        windowSize(t, const Size(1366, 768));
        await FakeServer().run(() async {
          await t.pumpWidget(postingCenter(me, record));
          await settle(t);
          final i = recentEntries(txns()).indexWhere((e) => e.ref == kNoorPaid);
          final onRow = key('posting-recent-void-$i');
          final inWindow = key('payment-entry-void');
          if (from == 'its window') {
            await press(t, key('posting-recent-view-$i'));
            expect(
              wordsOf(t, key('payment-entry-dialog')),
              startsWith('Payment | $kNoorPaid'),
            );
          }
          final door = from == 'its row' ? onRow : inWindow;
          expect(door, may ? findsOneWidget : findsNothing);
          if (may) {
            await press(t, door);
            final asked = wordsOf(t, find.byType(AlertDialog).last);
            expect(asked, contains('Void payment $kNoorPaid?'));
            for (final n in _his.keys) {
              expect(asked, contains(n));
            }
            expect(voided(), {false}, reason: 'nothing before the answer');
            await press(t, find.text('Void all 3 shares'));
            await settle(t, 20);
            expect(voided(), {true});
            expect(paid(), [0, 0, 0]);
            expect(bank(), 0);
            expect(partyBalance(alNoor, txns()), 216132);
          } else {
            expect(voided(), {false});
          }
          expect(t.takeException(), isNull);
          await t.pump(const Duration(seconds: 30));
          await t.pumpWidget(const SizedBox());
        });
      });
    }
  }
}
