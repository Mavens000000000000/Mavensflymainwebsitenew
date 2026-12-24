// Posting Center, Recent 10 entries: one payment is one entry (owner, 23
// December 2026: "in the Posting Center the received payment and the invoices
// it was put on show apart too. It is one entry, one voucher; which invoices
// are in it is seen by opening it, and as tags inside it: 15,252 and 73,868
// and 110,880 is the one payment of 200,000").
//
// His own figures, posted through the console's real repository over the
// in-memory database, and the real card at the sizes the staff work at.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/widgets/payment_tags.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

/// What each invoice took of the Rs 200,000.
const _shares = {kNoorA: 15252, kNoorB: 73868, kNoorC: 110880};

/// Three invoices, raised first, and one payment that pays all of them.
Future<void> _books({num onAccount = 0}) async {
  await seedExample();
  for (final id in noorIds.values) {
    store.docs.remove('invoices/$id');
  }
  store.docs.removeWhere((path, _) => path.startsWith('finTxns/'));
  noorIds.clear();
  for (final e in _shares.entries) {
    await raiseNoor(e.key, e.value);
  }
  await payExample(on: _shares, onAccount: onAccount);
}

List<RecentEntry> _recent() =>
    recentEntries(txns(), partyNames: {alNoor.id: alNoor.name});

/// The card in a page, as the Posting Center has it.
Future<void> _open(WidgetTester t, Size size, {double scale = 1}) async {
  windowSize(t, size);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    consoleWindows(
      const SingleChildScrollView(
        padding: EdgeInsets.all(12),
        child: RecentEntriesCard(),
      ),
    ),
  );
  await settle(t);
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// What the tags of the row [i] say, in order.
List<String> _tags(WidgetTester t, int i) => [
  for (final e
      in find
          .descendant(
            of: _key('posting-recent-tags-$i'),
            matching: find.byType(Text),
          )
          .evaluate())
    (e.widget as Text).data ?? '',
];

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  test(
    'a payment of Rs 200,000 on three invoices is one of the entries',
    () async {
      await FakeServer().run(_books);
      final all = _recent();
      final paid = [
        for (final e in all)
          if (e.first.voucher == VoucherType.receipt) e,
      ];
      expect(
        [for (final e in paid) (e.ref, e.totalPkr, e.legs)],
        [(kNoorPaid, 200000, 3)],
      );
      // The invoices themselves stay entries of their own.
      expect({
        for (final e in all)
          if (e.first.voucher == VoucherType.sale) e.ref: e.totalPkr,
      }, _shares);
      expect(all, hasLength(4));
    },
  );

  test('it counts as one of the ten: nine others stand beside it', () async {
    await FakeServer().run(_books);
    final paidAt = _recent().firstWhere((e) => e.ref == kNoorPaid).when;
    final others = [
      for (var i = 1; i <= 12; i++)
        FinTxn(
          id: 'x$i',
          date: paidAt.subtract(Duration(minutes: i)),
          voucher: VoucherType.expense,
          debitAccountId: 'rent',
          creditAccountId: 'cash',
          amountPkr: i * 100,
          refNo: 'EXP-$i',
        ),
    ];
    final ten = recentEntries([
      for (final t in txns())
        if (t.voucher == VoucherType.receipt) t,
      ...others,
    ]);
    expect(ten, hasLength(10));
    expect(ten.first.ref, kNoorPaid);
    expect(ten.last.ref, 'EXP-9');
  });

  test('a part that was voided is out of it, with its money', () async {
    await FakeServer().run(_books);
    final part = noorReceipts().firstWhere((r) => r.amountPkr == 73868);
    put(part.id, FinTxn.fromMap(part.id, {...part.toMap(), 'voided': true}));
    final paid = _recent().where((e) => e.ref == kNoorPaid).single;
    expect((paid.totalPkr, paid.legs), (126132, 2));
  });

  testWidgets('laptop: it stands open, one row of PKR 200,000 with its three '
      'invoices as tags', (t) async {
    await FakeServer().run(() async {
      await t.runAsync(_books);
      await _open(t, const Size(1366, 768));
      expect(find.text('PKR 200,000'), findsOneWidget);
      expect(find.text('PKR 73,868'), findsOneWidget, reason: 'its invoice');
      final i = _recent().indexWhere((e) => e.ref == kNoorPaid);
      expect(_tags(t, i), [
        '$kNoorA · 15,252',
        '$kNoorB · 73,868',
        '$kNoorC · 110,880',
      ]);
      expect(find.byType(PaymentTags), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  for (final (door, press) in [
    ('the row', 'posting-recent-'),
    ('View', 'posting-recent-view-'),
  ]) {
    testWidgets('$door opens the payment, with each of its invoices in it, '
        'and nothing is changed', (t) async {
      await FakeServer().run(() async {
        await t.runAsync(_books);
        await _open(t, laptop);
        final before = {for (final x in txns()) x.id: x.toMap().toString()};
        final i = _recent().indexWhere((e) => e.ref == kNoorPaid);
        await t.tap(_key('$press$i'));
        await settle(t);
        expect(
          wordsOf(t, _key('payment-entry-dialog')),
          startsWith('Payment | $kNoorPaid'),
        );
        expect(
          find.descendant(
            of: _key('payment-entry-dialog'),
            matching: find.text('Rs 200,000'),
          ),
          findsWidgets,
        );
        for (var p = 0; p < 3; p++) {
          expect(_key('payment-part-entry-$p'), findsOneWidget);
        }
        expect({for (final x in txns()) x.id: x.toMap().toString()}, before);
        expect(t.takeException(), isNull);
      });
    });
  }

  // It is one voucher (Release 3): Void asks about all of it, never about the
  // part that stands first, and Edit asks which part is wrong.
  for (final (door, press, asked) in [
    (
      'Void',
      'posting-recent-void-',
      'Void payment $kNoorPaid? | This payment of Rs 200,000 was shared over 3 '
          'invoices. All 3 shares are voided together:',
    ),
    (
      'Edit',
      'posting-recent-edit-',
      'Edit payment | $kNoorPaid | Which part is wrong?',
    ),
  ]) {
    testWidgets('$door on its row is for the whole payment, and nothing is '
        'changed before the answer', (t) async {
      await FakeServer().run(() async {
        await t.runAsync(_books);
        await _open(t, laptop);
        final before = {for (final x in txns()) x.id: x.toMap().toString()};
        final i = _recent().indexWhere((e) => e.ref == kNoorPaid);
        await t.tap(_key('$press$i'));
        await settle(t);
        final words = wordsOf(t, find.byType(AlertDialog).last);
        expect(words, startsWith(asked));
        for (final e in _shares.entries) {
          expect(words, contains(e.key));
        }
        await t.tap(find.text('Cancel').last);
        await settle(t);
        expect({for (final x in txns()) x.id: x.toMap().toString()}, before);
        expect(t.takeException(), isNull);
      });
    });
  }

  testWidgets('a tag opens its invoice', (t) async {
    await FakeServer().run(() async {
      await t.runAsync(_books);
      await _open(t, laptop);
      await t.tap(_key('payment-tag-$kNoorB'));
      await settle(t);
      expect(_key('payment-entry-dialog'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining(kNoorB),
        ),
        findsWidgets,
      );
    });
  });

  testWidgets('money that stays on the account is a tag of its own', (t) async {
    await FakeServer().run(() async {
      await t.runAsync(() => _books(onAccount: 5000));
      await _open(t, laptop);
      final i = _recent().indexWhere((e) => e.ref == kNoorPaid);
      expect(find.text('PKR 205,000'), findsOneWidget);
      expect(_tags(t, i).last, 'On account · 5,000');
    });
  });

  for (final (where, size, scale) in [
    ('phone', phone, 1.0),
    ('the smallest phone at large letters', const Size(360, 640), 1.3),
  ]) {
    testWidgets('$where: closed, its heading names the payment; opened, the '
        'whole of it fits', (t) async {
      await FakeServer().run(() async {
        await t.runAsync(_books);
        await _open(t, size, scale: scale);
        expect(
          t.widget<Text>(_key('posting-recent-hint')).data,
          contains(kNoorPaid),
        );
        expect(find.text('PKR 200,000'), findsNothing);
        await t.tap(_key('posting-recent-toggle'));
        await settle(t);
        expect(t.takeException(), isNull);
        final amount = t.getRect(find.text('PKR 200,000'));
        expect(amount.right, lessThanOrEqualTo(size.width - 12));
        expect(find.textContaining('$kNoorC · 110,880'), findsOneWidget);
        final i = _recent().indexWhere((e) => e.ref == kNoorPaid);
        final last = t.getRect(_key('posting-recent-void-$i'));
        expect(last.right, lessThanOrEqualTo(size.width - 12));
      });
    });
  }
}
