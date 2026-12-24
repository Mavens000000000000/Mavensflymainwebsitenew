// A part of a payment whose words lost the number of the payment. "Edit
// receipt" wrote the words of a receipt afresh until 23 December 2026, without
// "· Receipt MF-CRV-…"; the receipt's own paper kept the number. Such a payment
// of Rs 200,000 stood as two and three lines again, in every list.
//
// The owner's own figures (15,252 and 110,880 and 73,868) on the console's real
// screens; two of the three parts lost their number, the first one too, whose
// words speak for the line.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/payment_rows.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_reconcile.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  Future<void> on(
    WidgetTester t,
    Widget screen,
    Future<void> Function() body,
  ) => FakeServer().run(() async {
    await t.runAsync(() async {
      await seedExample(first: 15252);
      await payExample(on: {kNoorA: 15252, kNoorB: 110880, kNoorC: 73868});
      loseTheNumber(15252);
      loseTheNumber(110880);
    });
    expect(ledgerRows(noorReceipts()), hasLength(3), reason: 'by their words');
    windowSize(t, const Size(1366, 2400));
    await t.pumpWidget(consoleWindows(screen, me: ceo));
    await settle(t);
    await body();
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 30));
    await t.pumpWidget(const SizedBox());
  });

  /// The one line of the payment in [of], and none of a part.
  void whole(WidgetTester t, String of) {
    expect(of, contains('200,000'));
    expect(of, contains(kNoorPaid));
    expect(of, contains('$kNoorA · 15,252 | '));
    expect(of, contains('$kNoorB · 110,880 | '));
    expect(of, isNot(contains('MF-RCP-')));
  }

  testWidgets('Bank and Cash, and the window of the account', (t) async {
    await on(t, const BankCashScreen(), () async {
      whole(t, '${wordsOf(t, key('bank-move-0'))} | ');
      expect(key('bank-move-1'), findsNothing);
      await press(t, key('bank-account-bank'));
      final table = t.widget<Table>(key('report-table'));
      expect(table.children, hasLength(2), reason: 'the heading and one line');
      await press(t, find.text('Close').last);
      await t.tapAt(t.getTopLeft(key('bank-move-0')) + const Offset(24, 14));
      await settle(t);
      expect(
        wordsOf(t, key('payment-entry-dialog')),
        startsWith('Payment | $kNoorPaid | '),
      );
      expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 200,000');
    });
  });

  testWidgets('the Bank Book', (t) async {
    await on(t, const FinanceReportsScreen(), () async {
      await press(t, find.text('Bank Book'));
      await press(t, find.text('Save'));
      final table = t.widget<Table>(key('report-table'));
      expect(table.children, hasLength(3), reason: 'and the total');
      expect(wordsOf(t, key('report-table')), contains('200,000'));
    });
  });

  testWidgets('Bank reconciliation: one deposit to tick', (t) async {
    await on(t, const BankReconcileScreen(), () async {
      await press(t, find.byType(SearchPickerField));
      await press(t, find.text('Bank Account').last);
      expect(find.byType(CheckboxListTile), findsOneWidget);
      whole(t, '${wordsOf(t, key('reconcile-0'))} | ');
    });
  });

  testWidgets('Vouchers', (t) async {
    await on(
      t,
      const VouchersScreen(only: VoucherType.receipt),
      () async => whole(t, '${wordsOf(t)} | '),
    );
  });

  testWidgets('the General Ledger: all accounts, the bank, the agent', (
    t,
  ) async {
    await on(t, const GeneralLedgerScreen(), () async {
      expect(wordsOf(t), contains(kNoorPaid));
      expect(wordsOf(t), isNot(contains('MF-RCP-')));
      await press(t, key('gl-party'));
      await press(t, find.textContaining(alNoor.name).last);
      whole(t, '${wordsOf(t)} | ');
      expect(find.text('16,132'), findsWidgets);
    });
  });

  testWidgets('Recent entries: opened, it is the payment', (t) async {
    await on(
      t,
      const SingleChildScrollView(child: RecentEntriesCard()),
      () async {
        whole(t, '${wordsOf(t)} | ');
        await press(t, key('posting-recent-view-0'));
        expect(
          wordsOf(t, key('payment-entry-dialog')),
          startsWith('Payment | $kNoorPaid | '),
        );
      },
    );
  });
}
