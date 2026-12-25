// Owner, 25 Dec 2026: creating a salary account, "Sub-head for"
// offered only Not a sub-head / Customers and travel agents /
// Vendors. Salary accounts for each person must sit under the
// Salaries & Staff expense head, so every head A to Z is offered in
// a searchable picker, and a sub-head takes its head's type/group.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'support/console_look.dart';
import 'support/test_output.dart';

FinAccount _a(String id, String name, AccountType type, String group,
        {String parentId = '', bool enabled = true}) =>
    FinAccount(
        id: id,
        name: name,
        type: type,
        group: group,
        parentId: parentId,
        enabled: enabled);

final _chart = [
  _a('cash', 'Cash in Hand', AccountType.asset, 'Cash & Bank'),
  _a('ar', 'Accounts Receivable (Customers)', AccountType.asset,
      'Receivables'),
  _a('ar_agents', 'Receivable - Travel Agents', AccountType.asset,
      'Receivables',
      parentId: 'ar'),
  _a('ap', 'Accounts Payable (Vendors)', AccountType.liability, 'Payables'),
  _a('owner_capital', 'Owner Capital', AccountType.equity, 'Equity'),
  _a('sales_visas', 'Sales — Visas', AccountType.income, 'Sales'),
  _a('cos_visas', 'Cost of Sales — Visas', AccountType.expense,
      'Cost of Sales'),
  _a('salaries', 'Salaries & Staff', AccountType.expense,
      'Operating Expenses'),
  _a('rent', 'Office Rent', AccountType.expense, 'Operating Expenses'),
  _a('old', 'Old Head', AccountType.expense, 'Operating Expenses',
      enabled: false),
];

Future<void> _fonts() async {
  Future<void> load(String family, String file) async {
    final l = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await l.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

void main() {
  setUpAll(_fonts);

  test('every head A to Z is offered, expense heads included', () {
    final heads = headAccounts(_chart);
    expect(heads.map((h) => h.id), [
      'cash', 'ar', // Asset
      'ap', // Liability
      'owner_capital', // Equity
      'sales_visas', // Income
      'cos_visas', 'rent', 'salaries', // Expense, group then A-Z
    ]);
    // Sub-heads and disabled accounts are not heads to file under.
    expect(heads.any((h) => h.id == 'ar_agents'), isFalse);
    expect(heads.any((h) => h.id == 'old'), isFalse);
    // Editing an account never offers itself.
    expect(headAccounts(_chart, excludeId: 'salaries')
        .any((h) => h.id == 'salaries'), isFalse);
  });

  test('a salary account under Salaries & Staff is an expense', () {
    final salaries = _chart.firstWhere((a) => a.id == 'salaries');
    final salary = subHeadAccount(name: 'Test Person Salary Account',
        parent: salaries);
    expect(salary.parentId, 'salaries');
    expect(salary.type, AccountType.expense);
    expect(salary.group, 'Operating Expenses');
    // And it stands directly under its head in the chart.
    final tree = accountTree([
      ..._chart,
      FinAccount(
          id: 'salaries_1',
          name: salary.name,
          type: salary.type,
          group: salary.group,
          parentId: salary.parentId),
    ]);
    final at = tree.indexWhere((n) => n.account.id == 'salaries');
    expect(tree[at].kids, 1);
    expect(tree[at + 1].account.id, 'salaries_1');
    expect(tree[at + 1].depth, 1);
  });

  test('standard heads are offered before they exist', () {
    final offered = offeredHeadAccounts(_chart);
    final ids = offered.map((h) => h.id).toList();
    expect(ids, containsAll(['salaries', 'salaries_payable',
      'depreciation', 'software_subscriptions', 'loans_payable']));
    // Already in the chart: offered once, not twice.
    expect(ids.where((id) => id == 'salaries').length, 1);
    expect(standardGroupsFor(AccountType.expense),
        contains('Operating Expenses'));
    expect(accountIdFor('Test Person Salary Account', 'salaries', {}),
        'salaries_test_person_salary_account');
    expect(
        accountIdFor('Test Person Salary Account', 'salaries',
            {'salaries_test_person_salary_account'}),
        'salaries_test_person_salary_account_2');
    expect(accountIdFor('New Head', '', {}), 'new_head');
  });

  testWidgets('the picker: search salary, choose the expense head',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    var chosen = '';
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        builder: consoleLookBuilder,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 420,
              child: StatefulBuilder(
                builder: (context, setState) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('New Account',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 16),
                    const TextField(
                      decoration: InputDecoration(
                          labelText: 'Account name *'),
                      controller: null,
                    ),
                    const SizedBox(height: 16),
                    SearchPickerField(
                      key: const ValueKey('account-subhead-of'),
                      label: 'Head account (sub-head under)',
                      hint: 'Not a sub-head — top-level account',
                      searchHint: 'Search heads: salary, rent, sales…',
                      icon: Icons.account_tree_outlined,
                      noneLabel: 'Not a sub-head — top-level account',
                      value: chosen,
                      options: [
                        for (final h in offeredHeadAccounts(_chart))
                          PickOption(h.id, h.name,
                              subtitle: [
                                h.type.label,
                                if (h.group.isNotEmpty) h.group,
                                'Code ${h.id}',
                              ].join(' · '),
                              tag: h.type.label,
                              search: headSearchWords(h)),
                      ],
                      onChanged: (v) => setState(() => chosen = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('account-subhead-of')));
    await tester.pumpAndSettle();
    // All heads are there, expense included — not only customers/vendors.
    expect(find.text('Cash in Hand'), findsWidgets);
    // Search brings the salary head straight up.
    await tester.enterText(find.byType(TextField).last, 'salary');
    await tester.pumpAndSettle();
    expect(find.text('Salaries & Staff'), findsWidgets);
    expect(find.text('Salaries Payable'), findsWidgets);

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = testOutputFile('chart-subheads.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    });

    await tester.tap(find.text('Salaries & Staff').last);
    await tester.pumpAndSettle();
    expect(chosen, 'salaries');
  });
}
