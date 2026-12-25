// Owner, 25 Dec 2026: the finance dashboard's one "Expenses" tile
// mixed Cost of Sales with Operating Expenses and read as office
// spending alone, and the Profit & Loss put Other Expenses inside
// Operating Expenses. Both now stand apart. Display only: heads,
// posting and balances are untouched.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';

import 'support/console_as.dart';
import 'support/shots.dart';
import 'support/signed_in.dart';

FinAccount _acc(String id, String name, AccountType type, String group) =>
    FinAccount(id: id, name: name, type: type, group: group);

void main() {
  setUpAll(() async {
    await installSignedIn();
    await loadConsoleFonts();
  });
  tearDownAll(deleteOwnShots);

  // Hand math: Income 100,000. Cost of Sales 40,000, so Gross
  // Profit 60,000. Operating Expenses 15,000 and Other Expenses
  // 5,000, so Net Profit 40,000. Total expenses 60,000.
  final pnl = PnlResult(
    {_acc('sales_visas', 'Sales — Visas', AccountType.income, 'Sales'): 100000},
    {
      _acc('cost_visas', 'Cost of Sales — Visas', AccountType.expense,
          'Cost of Sales'): 40000,
      _acc('rent', 'Office Rent', AccountType.expense,
          'Operating Expenses'): 15000,
      _acc('donations', 'Donations', AccountType.expense,
          'Other Expenses'): 5000,
    },
  );

  test('the three expense families add up and gross/net hold', () {
    expect(pnl.totalCostOfSales, 40000);
    expect(pnl.totalOperatingExpenses, 15000);
    expect(pnl.totalOtherExpenses, 5000);
    expect(
        pnl.totalCostOfSales +
            pnl.totalOperatingExpenses +
            pnl.totalOtherExpenses,
        pnl.totalExpenses);
    expect(pnl.totalExpenses, 60000);
    expect(pnl.grossProfit, 60000);
    expect(pnl.netProfit, 40000);
  });

  test('P&L rows put Other Expenses in its own section', () {
    final rows = pnlReportRows(pnl, (n) => '$n');
    final titles = [for (final r in rows) r.first];
    expect(titles, [
      'INCOME',
      '  Sales — Visas',
      'Total Income',
      'COST OF SALES',
      '  Cost of Sales — Visas',
      'Total cost of sales',
      'Gross Profit',
      'OPERATING EXPENSES',
      '  Office Rent',
      'Total operating expenses',
      'OTHER EXPENSES',
      '  Donations',
      'Total other expenses',
      'NET PROFIT',
    ]);
    expect(rows.last.last, '40000');
    // No Other Expenses, no empty section.
    final plain = PnlResult(pnl.income, {
      _acc('rent', 'Office Rent', AccountType.expense,
          'Operating Expenses'): 15000,
    });
    expect(pnlReportRows(plain, (n) => '$n').map((r) => r.first),
        isNot(contains('OTHER EXPENSES')));
  });

  testShots('dashboard tiles split cost of sales from operating',
      (t) async {
    await FakeServer(const {}).run(() async {
      await pumpConsoleAs(t, ceoLogin, door: Workspace.finance);
      await openSection(t, 'Finance Dashboard');
      expect(find.text('COST OF SALES'), findsOneWidget);
      expect(find.text('OPERATING EXPENSES'), findsOneWidget);
      expect(find.text('EXPENSES'), findsNothing);
      await t.ensureVisible(find.text('COST OF SALES'));
      await t.pumpAndSettle();
      final file = await shoot(t, '01-cost-of-sales-tiles');
      expect(file.lengthSync(), greaterThan(20000));
      await leaveConsole(t);
    });
  });
}
