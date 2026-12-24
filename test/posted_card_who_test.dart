// Who changes an entry from the card after its posting: whom the entry's own
// window lets, and nobody else. Every login of the console on the entries of
// one morning, posted through the console's own windows: at each of them the
// card has Edit exactly when the window behind its View has it, and says why
// when it has none. Made-up names only.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/posted_card.dart';

import 'support/accounts_desk.dart';
import 'support/console_as.dart'
    show
        accountsLogin,
        ceoLogin,
        financeRecord,
        managerLogin,
        operationsLogin,
        salesLogin,
        tickedLogin;

/// What Finance Users ticks for a clerk who posts and prints.
const _clerk = ['view', 'post', 'journal', 'invoice', 'export', 'parties'];

/// The login, its record in Finance Users, and whether it changes an entry.
final _logins = <String, (StaffMember, FinanceUser?, bool)>{
  'the CEO': (ceoLogin, null, true),
  'the Accounts & Finance Manager': (deskManager, deskManagerPerms, true),
  'a clerk whose record says Finance Manager': (
    accountsLogin,
    financeRecord(accountsLogin, _clerk, role: 'financeManager'),
    true,
  ),
  'a clerk of Accounts': (
    accountsLogin,
    financeRecord(accountsLogin, _clerk, role: 'accountant'),
    false,
  ),
  'a clerk with no record in Finance Users': (accountsLogin, null, false),
  'Sales, "Also: work as Accounts"': (tickedLogin, null, false),
  'Sales': (salesLogin, null, false),
  'Operations': (operationsLogin, null, false),
  'the Manager': (managerLogin, null, false),
};

/// The finance rights the console itself works out for [me].
Future<FinanceUser> _rightsOf(StaffMember me, FinanceUser? record) async {
  final books = ProviderContainer(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      financeUsersProvider.overrideWith((ref) => Stream.value([?record])),
    ],
  );
  // Listened to: a stream nobody listens to never gives its first value, and
  // the rights of the CEO do not ask for the records.
  books.listen(staffSelfProvider, (_, _) {});
  books.listen(financeUsersProvider, (_, _) {});
  books.listen(finPermsProvider, (_, _) {});
  await books.read(staffSelfProvider.future);
  await books.read(financeUsersProvider.future);
  final rights = books.read(finPermsProvider);
  books.dispose();
  return rights;
}

/// [e] as if [login] had posted it.
PostedEntry _by(PostedEntry e, String login) => PostedEntry(
  kind: e.kind,
  number: e.number,
  by: login,
  posted: e.posted,
  rows: e.rows,
  receipts: e.receipts,
  invoice: e.invoice,
  names: e.names,
  clearingId: e.clearingId,
  currency: e.currency,
  narration: e.narration,
);

/// The windows View opens, by the key of their Edit.
const _edits = [
  'voucher-detail-edit',
  'payment-entry-edit',
  'invoice-detail-edit',
];

/// One posting for each kind of window, made once for all of these tests.
(Map<String, Map<String, dynamic>>, List<PostedEntry>)? _posted;

/// A payment over three invoices, an expense, a credit note, an invoice and a
/// journal, posted through the console's own windows.
Future<List<PostedEntry>> _morning(WidgetTester t) async {
  if (_posted case (final books, final sitting)) {
    desk.docs
      ..clear()
      ..addAll({
        for (final e in books.entries) e.key: {...e.value},
      });
    return sitting;
  }
  await openDesk(t, const PostingCenterScreen());
  for (final post in <Future<void> Function(WidgetTester)>[
    receiveFromAlNoor,
    postExpense,
    (t) => postNote(t, credit: true),
    postWaitingBooking,
  ]) {
    await post(t);
    await press(t, key('posted-close'));
  }
  await postJournal(t);
  final sitting = ProviderScope.containerOf(
    t.element(find.byType(PostingCenterScreen)),
  ).read(postedSittingProvider);
  await t.pumpWidget(const SizedBox());
  _posted = (
    {
      for (final e in desk.docs.entries) e.key: {...e.value},
    },
    sitting,
  );
  return sitting;
}

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  for (final MapEntry(key: name, value: (me, record, changes))
      in _logins.entries) {
    testWidgets('$name: Edit on the card exactly when the window behind View '
        'has it', (t) async {
      await FakeServer({
        '/admin/next-invoice-number': {'number': 'MF-INV-20261224-0001'},
      }).run(() async {
        final morning = await _morning(t);
        expect(morning, hasLength(5));
        final rights = (await t.runAsync(() => _rightsOf(me, record)))!;
        await openDesk(
          t,
          const Center(child: Text('Desk')),
          me: me,
          perms: rights,
        );
        final page = t.element(find.text('Desk'));
        final accounts =
            me.worksAccounts || me.department == Department.superAdmin;
        // Outside Accounts a login posts an invoice and nothing else.
        final mine = [
          for (final e in morning)
            if (accounts || e.invoice != null) _by(e, me.email),
        ];
        final sitting = ProviderScope.containerOf(
          page,
        ).read(postedSittingProvider.notifier);
        mine.take(mine.length - 1).forEach(sitting.add);
        unawaited(PostedPlace.of(page).show(mine.last));
        await settle(t);

        for (final (i, e) in mine.reversed.indexed) {
          final where = e.kind.title;
          final onCard = key('posted-edit').evaluate().isNotEmpty;
          expect(
            key('posted-why-not-edit').evaluate().isNotEmpty,
            !onCard,
            reason: '$where: a button, or why there is none',
          );
          if (e.invoice == null) expect(onCard, changes, reason: where);
          await press(t, key('posted-view'));
          final inWindow = [
            for (final k in _edits)
              if (key(k).evaluate().isNotEmpty) k,
          ];
          expect(onCard, inWindow.isNotEmpty, reason: '$where: $inWindow');
          await t.tap(find.text('Close').last);
          await settle(t, 8);
          if (i < mine.length - 1) await press(t, key('posted-back'));
        }
      });
      expect(t.takeException(), isNull);
    });
  }
}
