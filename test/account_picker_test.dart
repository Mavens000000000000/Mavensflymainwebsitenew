import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/widgets/account_picker.dart';

void main() {
  const accounts = [
    FinAccount(id: 'cash', name: 'Cash in Hand', type: AccountType.asset),
    FinAccount(id: 'bank', name: 'Bank Account', type: AccountType.asset),
    FinAccount(id: 'ar', name: 'Accounts Receivable', type: AccountType.asset),
    FinAccount(id: 'ar2', name: 'Accounts Receivable', type: AccountType.asset),
    FinAccount(id: 'rent', name: 'Office Rent', type: AccountType.expense),
    FinAccount(
        id: 'bank_charges', name: 'Bank Charges', type: AccountType.expense),
  ];

  Future<List<String>> pump(WidgetTester t, {String? allLabel}) async {
    final picked = <String>[];
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 400,
                child: AccountPickerField(
                    accounts: accounts,
                    value: '',
                    allLabel: allLabel,
                    onChanged: picked.add)))));
    await t.tap(find.byType(AccountPickerField));
    await t.pumpAndSettle();
    return picked;
  }

  testWidgets('typing a name narrows the list and Enter chooses the first',
      (t) async {
    final picked = await pump(t);
    await t.enterText(find.byKey(const ValueKey('account-search')), 'rent');
    await t.pump();
    expect(find.byKey(const ValueKey('account-option-rent')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-option-cash')), findsNothing);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(picked, ['rent']);
  });

  testWidgets('the arrow keys move the highlight before Enter', (t) async {
    final picked = await pump(t);
    await t.enterText(find.byKey(const ValueKey('account-search')), 'bank');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(picked, ['bank_charges']);
  });

  testWidgets('two accounts with one name show their codes', (t) async {
    await pump(t);
    await t.enterText(find.byKey(const ValueKey('account-search')), 'receiv');
    await t.pump();
    expect(find.text('Code ar'), findsOneWidget);
    expect(find.text('Code ar2'), findsOneWidget);
  });

  testWidgets('nothing found says so, and "all" is offered when asked',
      (t) async {
    final picked = await pump(t, allLabel: 'All accounts');
    await t.tap(find.byKey(const ValueKey('account-option-all')));
    await t.pumpAndSettle();
    expect(picked, ['']);
    await t.tap(find.byType(AccountPickerField));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('account-search')), 'zzz');
    await t.pump();
    expect(find.byKey(const ValueKey('account-none')), findsOneWidget);
  });
}
