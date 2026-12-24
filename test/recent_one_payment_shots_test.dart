// Pictures of the Posting Center's recent entries with one payment on three
// invoices, for the owner to look at: his own figures with made-up names, on
// the console's real repository over the in-memory database.
//
//     MF_SHOTS_DIR=/some/folder flutter test \
//         test/recent_one_payment_shots_test.dart
//
// Without the folder the test only proves that nothing runs over its edge.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart';
import 'support/signed_in.dart';

/// The day's other work, so that the list looks as it does in the office.
void _others() {
  final now = DateTime.now();
  void add(
    int minutes,
    VoucherType voucher,
    String ref,
    num amount,
    String words, {
    String debit = 'rent',
    String credit = 'bank',
  }) => put(
    ref,
    FinTxn(
      id: ref,
      date: now.subtract(Duration(minutes: minutes)),
      createdAt: now.subtract(Duration(minutes: minutes)),
      voucher: voucher,
      debitAccountId: debit,
      creditAccountId: credit,
      amountPkr: amount,
      refNo: ref,
      description: words,
    ),
  );

  add(35, VoucherType.expense, 'MF-VCH-261223-190211', 45000, 'Office rent');
  add(48, VoucherType.expense, 'MF-VCH-261223-184902', 8200, 'Courier');
  add(
    64,
    VoucherType.transfer,
    'MF-VCH-261223-183315',
    100000,
    'Cash from the bank for the week',
    debit: 'cash',
  );
}

Future<void> _books() async {
  await seedExample();
  store.docs.removeWhere(
    (path, _) => path.startsWith('finTxns/') || path.startsWith('invoices/'),
  );
  noorIds.clear();
  await raiseNoor(kNoorA, 15252);
  await raiseNoor(kNoorB, 73868);
  await raiseNoor(kNoorC, 110880);
  // The invoices are of last week: today's list has the money only.
  for (final t in txns()) {
    final then = DateTime.now().subtract(const Duration(days: 6));
    put(t.id, FinTxn.fromMap(t.id, {...t.toMap(), 'createdAt': then}));
  }
  _others();
  await payExample(
    on: const {kNoorA: 15252, kNoorB: 73868, kNoorC: 110880},
    paidAt: DateTime.now(),
  );
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });
  tearDownAll(deleteOwnShots);

  for (final (where, size) in [
    ('1366', const Size(1366, 900)),
    // The card by itself, as wide as its rows need: larger letters on a
    // picture that is looked at on a phone.
    ('card', const Size(884, 640)),
    ('390', phone),
  ]) {
    for (final dark in [false, true]) {
      final name = '$where${dark ? '-night' : ''}';
      testShots('recent entries, $name', (t) async {
        await FakeServer().run(() async {
          night(dark);
          await t.runAsync(_books);
          await pumpForShots(
            t,
            consoleWindows(
              SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  size.width > 900 ? 252 : 12,
                  16,
                  size.width > 900 ? 16 : 12,
                  16,
                ),
                child: const RecentEntriesCard(),
              ),
            ),
            size,
          );
          await settle(t);
          if (find.text('Expense').evaluate().isEmpty) {
            await t.tap(find.byKey(const ValueKey('posting-recent-toggle')));
            await settle(t);
          }
          await shoot(t, 'recent-$name');
          await t.tap(find.byKey(const ValueKey('posting-recent-view-0')));
          await settle(t);
          await shoot(t, 'recent-$name-opened');
          await t.pumpWidget(const SizedBox());
        });
      });
    }
  }
}
