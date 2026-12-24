// The CEO's own front page (owner, 23 December 2026). His one payment of
// Rs 200,000 stood under LATEST TRANSACTIONS as 15,252 and 110,880 and 73,868,
// and took three of its six lines: "it is one receipt, posted once, and the
// receipts show apart". It is one line there too, with all of its money, says
// how many invoices it went on, and opens the payment.
//
// His own figures, posted through the console's real repository over the
// in-memory database, and the real page at the sizes he looks at it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/dashboard/ceo_overview.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show rs;

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _his = {kNoorA: 15252, kNoorB: 110880, kNoorC: 73868};

/// The lines under LATEST TRANSACTIONS, from the top.
List<String> _latest(WidgetTester t) => [
  for (final e
      in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey &&
                '${(w.key! as ValueKey).value}'.startsWith('ceo-txn-'),
          )
          .evaluate())
    wordsOf(t, find.byKey(e.widget.key!)),
];

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });
  setUp(() async {
    await seedExample(first: 15252);
    await payExample(on: _his);
  });

  Future<void> page(
    WidgetTester t,
    Size size,
    Future<void> Function() body,
  ) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      await t.pumpWidget(
        consoleWindows(
          const SingleChildScrollView(
            padding: EdgeInsets.all(12),
            child: CeoOverview(),
          ),
          me: ceo,
        ),
      );
      await settle(t);
      await body();
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 30));
      await t.pumpWidget(const SizedBox());
    });
  }

  Finder line(String of) => find.ancestor(
    of: find.textContaining(of),
    matching: find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey &&
          '${(w.key! as ValueKey).value}'.startsWith('ceo-txn-'),
    ),
  );

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: his Rs 200,000 is one line, says its three invoices, '
        'and opens as the one payment it is', (t) async {
      await page(t, size, () async {
        final lines = _latest(t);
        expect(lines, hasLength(4), reason: 'one payment and three invoices');
        expect(lines.where((l) => l.contains('· Payment MF-INV-')), isEmpty);
        final [paid] = [
          for (final l in lines)
            if (l.contains('Payment received — Al Noor Travels')) l,
        ];
        expect(paid, contains('3 invoices'));
        expect(paid, endsWith('PKR 200,000'));

        await press(t, line('Payment received'));
        final window = wordsOf(t, key('payment-entry-dialog'));
        expect(window, startsWith('Payment | $kNoorPaid'));
        for (final e in _his.entries) {
          expect(window, contains(e.key));
          expect(window, contains(rs(e.value)));
        }
      });
    });
  }

  testWidgets('it is one of the six: five others stand beside it, a plain '
      'expense opens too', (t) async {
    for (var i = 1; i <= 8; i++) {
      put(
        'tea$i',
        FinTxn(
          voucher: VoucherType.expense,
          // Yesterday: after the payment, so the payment is not the newest.
          date: noorPaidOn.add(Duration(hours: i <= 2 ? 24 : -24 * i)),
          debitAccountId: 'rent',
          creditAccountId: 'cash',
          amountPkr: 100 + i,
          refNo: 'MF-VCH-$i',
          description: 'Tea $i',
        ),
      );
    }
    await page(t, laptop, () async {
      final lines = _latest(t);
      expect(lines, hasLength(6));
      expect(lines.where((l) => l.contains('PKR 200,000')), hasLength(1));
      expect(lines.where((l) => l.contains('Tea')), isNotEmpty);
      await press(t, line('Tea 1'));
      expect(wordsOf(t, find.byType(AlertDialog)), contains('MF-VCH-1'));
    });
  });

  testWidgets('money that stays on the account is said beside the invoices', (
    t,
  ) async {
    await seedExample(first: 15252);
    await payExample(on: const {kNoorA: 15252, kNoorB: 73868}, onAccount: 880);
    await page(t, laptop, () async {
      final [paid] = [
        for (final l in _latest(t))
          if (l.contains('Payment received')) l,
      ];
      expect(paid, contains('2 invoices + on account'));
      expect(paid, endsWith('PKR 90,000'));
    });
  });

  testWidgets('the Posting Center\'s own figure counts it once too', (t) async {
    for (final r in noorReceipts()) {
      store.docs['finTxns/${r.id}']!['approved'] = false;
    }
    windowSize(t, laptop);
    await FakeServer().run(() async {
      await t.pumpWidget(consoleWindows(const PostingCenterScreen()));
      await settle(t);
      expect(
        wordsOf(t, find.byKey(const ValueKey<String?>('kpi-approval'))),
        allOf(contains('| 1 |'), contains('PKR 200,000')),
      );
      await t.pump(const Duration(seconds: 30));
      await t.pumpWidget(const SizedBox());
    });
  });

  test('a payment that waits for approval is one thing to approve, as the '
      'Vouchers list counts it', () {
    for (final r in noorReceipts()) {
      store.docs['finTxns/${r.id}']!['approved'] = false;
    }
    int waiting() => CeoFigures(
      invoices: const <InvoiceDoc>[],
      txns: txns(),
      accounts: const [],
      now: noorPaidOn,
    ).awaitingApproval;
    expect(waiting(), 1);
    put(
      'tea',
      FinTxn(
        voucher: VoucherType.expense,
        date: noorPaidOn,
        debitAccountId: 'rent',
        creditAccountId: 'cash',
        amountPkr: 500,
        refNo: 'MF-VCH-7',
        approved: false,
      ),
    );
    expect(waiting(), 2);
    // Nothing of it counts as collected before it is approved.
    expect(partyBalance(alNoor, txns()), 216132);
  });
}
