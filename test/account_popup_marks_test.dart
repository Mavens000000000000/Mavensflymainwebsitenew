// What the account popups say about the accounts in them: a till is cash
// and not a bank, no row shows an id of the database as if it were a
// code, the account already chosen is marked, and a box reached with the
// Tab key looks like a box in use. The chart of accounts had the faults
// of the account popup: Enter with nothing typed took its first account,
// a mouse lying still moved the choice, and "bank" was Cash in Hand,
// the first account under Cash & Bank. Every name is made up.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/admin_reconcile.dart';
import 'package:mavensfly/features/admin/booking_cost_link.dart';
import 'package:mavensfly/features/admin/widgets/account_picker.dart';
import 'package:mavensfly/features/admin/widgets/entry_shell.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

const _bankId = 'q7Zk2LmN8pXr4TvW1yBc';
const _accounts = <FinAccount>[
  FinAccount(
      id: kCashId,
      name: 'Cash in Hand',
      type: AccountType.asset,
      group: 'Cash & Bank',
      isCash: true),
  FinAccount(
      id: kBankId,
      name: 'Bank Account',
      type: AccountType.asset,
      group: 'Cash & Bank',
      isCash: true),
  FinAccount(
      id: _bankId,
      name: 'Test Bank · 4321',
      type: AccountType.asset,
      group: 'Cash & Bank',
      isCash: true,
      notes: 'Bank · 00998874321'),
  FinAccount(
      id: 'cb_m1x2y3',
      name: 'Test Pay',
      type: AccountType.asset,
      group: 'Cash & Bank',
      isCash: true,
      notes: 'Wallet · 0300 0000009'),
  FinAccount(
      id: 'cb_m1x2y4',
      name: 'Front desk',
      type: AccountType.asset,
      group: 'Cash & Bank',
      isCash: true,
      notes: 'Cash'),
  FinAccount(id: 'advances', name: 'Advances', type: AccountType.asset),
  FinAccount(
      id: 'rent_advance', name: 'Office Rent Advance', type: AccountType.asset),
  FinAccount(id: 'sales', name: 'Visa Sales', type: AccountType.income),
  FinAccount(id: 'rent', name: 'Office Rent', type: AccountType.expense),
];

const _parties = <Party>[
  Party(id: 'A1', name: 'Test Tours One', type: 'agent', code: 'AG-0001'),
  Party(id: 'A2', name: 'Test Tours Two', type: 'agent', code: 'AG-0002'),
];

const _vendors = <VendorName>[
  (id: 'v1', name: 'Test Hotel House', code: 'VN-0001', city: 'Makkah', services: ['hotels']),
  (id: 'v5', name: 'Test Twin Hotels', code: 'VN-0005', city: 'Makkah', services: ['hotels']),
  (id: 'v6', name: 'Test Twin Hotels', code: 'VN-0006', city: 'Madinah', services: ['hotels']),
];

Future<void> _pump(WidgetTester t, Widget child,
    {Size size = const Size(1440, 1100)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
      overrides: [
        finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
        partiesProvider.overrideWith((ref) => Stream.value(_parties)),
        finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
        finPermsProvider.overrideWithValue(
            const FinanceUser(email: 'desk@example.test', admin: true)),
        staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
            email: 'desk@example.test',
            name: 'Test Owner',
            department: Department.superAdmin))),
        fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
        bookingCostsApiProvider.overrideWithValue(_Costs()),
        vendorNamesProvider.overrideWith((ref) async => _vendors),
        vendorCanAddProvider.overrideWith((ref) async => false),
      ],
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Scaffold(body: child))));
  await t.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));
Finder _row(String id) => _key('picker-option-$id');
Finder _account(String id) => _key('account-option-$id');

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _enter(WidgetTester t) async {
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pumpAndSettle();
}

String _texts(WidgetTester t, Finder f) => t
    .widgetList<Text>(find.descendant(of: f, matching: find.byType(Text)))
    .map((x) => x.data ?? x.textSpan!.toPlainText())
    .join(' | ');

/// The id of the row Enter would take, as it is coloured; '-' for none.
String _marked(WidgetTester t) {
  for (final e in find
      .byWidgetPredicate((w) => w is InkWell && '${w.key}'.contains('-option-'))
      .evaluate()) {
    final row = e.findAncestorWidgetOfExactType<Material>();
    if (row?.color == cc.gold100) {
      return (e.widget.key! as ValueKey<String>).value.split('-option-').last;
    }
  }
  return '-';
}

class _Costs implements BookingCostsApi {
  @override
  Future<Map<String, BookingCosts>> all() async => const {};
  @override
  Future<List<VendorBill>> vendorBills(String vendorId) async => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  group('cash and bank accounts', () {
    /// Every row of the open popup, by its id.
    Map<String, String> rows(WidgetTester t) => {
          for (final a in _accounts)
            if (a.isCash) a.id: _texts(t, _row(a.id)),
        };
    const said = {
      kCashId: 'CI | Cash in Hand | CASH',
      kBankId: 'BA | Bank Account | BANK',
      // The end of its number is under the name: on a phone a long name
      // is cut before the digits it ends in.
      _bankId: 'TB | Test Bank · 4321 | Ends in 4321 | BANK',
      'cb_m1x2y3': 'TP | Test Pay | Ends in 0009 | WALLET',
      'cb_m1x2y4': 'FD | Front desk | CASH',
    };

    testWidgets('on a receipt: what each one is, and no database id',
        (t) async {
      final chosen = <String>[];
      await _pump(
          t,
          Center(
              child: SizedBox(
                  width: 320,
                  child: CashAccountField(value: '', onChanged: chosen.add))));
      await _tap(t, find.byType(SearchPickerField));
      expect(rows(t), said);
      // The number of the account finds it; the letters of its id do not.
      await t.enterText(_key('picker-search'), _bankId.substring(0, 6));
      await t.pumpAndSettle();
      expect(_row(_bankId), findsNothing);
      await t.enterText(_key('picker-search'), '0099887');
      await t.pumpAndSettle();
      await _enter(t);
      expect(chosen, [_bankId]);
    });

    testWidgets('on bank reconciliation the till is cash', (t) async {
      await _pump(t, const BankReconcileScreen());
      await _tap(t, find.byType(SearchPickerField));
      expect(rows(t), said);
    });
  });

  testWidgets('a journal line opens on the account it holds', (t) async {
    await _pump(t, const JournalEntryScreen());
    final browse = _key('journal-browse-0');
    await _tap(t, browse);
    expect(_marked(t), '-');
    await t.enterText(_key('picker-search'), 'AG-0002');
    await t.pumpAndSettle();
    await _enter(t);
    expect(find.text('Agent · AG-0002'), findsOneWidget);
    await _tap(t, browse);
    final row = _row(_marked(t));
    expect(_texts(t, row), contains('Test Tours Two'));
    expect(find.descendant(of: row, matching: find.byIcon(Icons.check_circle)),
        findsOneWidget);
    // Enter keeps it.
    await _enter(t);
    expect(find.text('Agent · AG-0002'), findsOneWidget);
    // The other line has none.
    await _tap(t, _key('journal-browse-1'));
    expect(_marked(t), '-');
  });

  group('the vendor popup', () {
    testWidgets('marks the vendor in the box, and Enter keeps it', (t) async {
      final name = TextEditingController();
      final ids = <String>[];
      await _pump(
          t,
          Center(
              child: SizedBox(
                  width: 400,
                  child: VendorField(
                      controller: name, service: 'hotel', onPicked: ids.add))));
      final box = _key('vendor-field');
      await _tap(t, box);
      expect(_marked(t), '-');
      await _tap(t, _row('v6'));
      await _tap(t, box);
      expect(_marked(t), 'v6');
      await _enter(t);
      expect(_key('picker-search'), findsNothing);
      expect(name.text, 'Test Twin Hotels');
      expect(ids, ['v6']);
    });

    testWidgets('of two vendors of one name it marks the one the form holds',
        (t) async {
      const c = BookingComponent(
          id: 'c1',
          kind: 'hotel',
          supplierName: 'Test Twin Hotels',
          supplierId: 'v6');
      const b = ConfirmedBooking(
          number: 'BK-1', customerName: 'Test Person', components: [c]);
      await _pump(t, const BookingCostLinkDialog(b: b, c: c));
      // Its code tells it from the other one.
      expect(find.text('VN-0006'), findsOneWidget);
      await _tap(t, _key('vendor-field'));
      expect(_marked(t), 'v6');
    });

    testWidgets('a name without an account behind it is searched for',
        (t) async {
      const c = BookingComponent(
          id: 'c1', kind: 'hotel', supplierName: 'Test Hotel House');
      const b = ConfirmedBooking(
          number: 'BK-1', customerName: 'Test Person', components: [c]);
      await _pump(t, const BookingCostLinkDialog(b: b, c: c));
      await _tap(t, _key('vendor-field'));
      expect(_row('v5'), findsNothing);
      expect(_marked(t), 'v1');
      // Nothing says it is chosen already: it is not.
      expect(find.byIcon(Icons.check_circle), findsNothing);
    });
  });

  group('the Tab key', () {
    for (final (what, box, search) in [
      (
        'an account box',
        SearchPickerField(
            label: 'Account',
            value: 'A1',
            options: const [PickOption('A1', 'Test Tours One')],
            onChanged: (_) {}),
        'picker-search'
      ),
      (
        'a box of the chart of accounts',
        AccountPickerField(accounts: _accounts, value: 'rent', onChanged: (_) {}),
        'account-search'
      ),
    ]) {
      testWidgets('$what shows that it is reached, and Enter opens it',
          (t) async {
        await _pump(
            t,
            Center(
                child: SizedBox(
                    width: 400,
                    child: Column(children: [box, const TextField()]))));
        bool reached() => t
            .widget<InputDecorator>(find.byType(InputDecorator).first)
            .isFocused;
        expect(reached(), isFalse);
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pumpAndSettle();
        expect(reached(), isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(_key(search), findsOneWidget);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(_key(search), findsNothing);
        expect(reached(), isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pumpAndSettle();
        expect(reached(), isFalse);
      });
    }
  });

  group('the chart of accounts', () {
    final search = _key('account-search');
    late List<String> chosen;

    Future<void> open(WidgetTester t,
        {String value = '', String? all, List<FinAccount>? accounts}) async {
      chosen = [];
      await _pump(
          t,
          Center(
              child: SizedBox(
                  width: 400,
                  child: AccountPickerField(
                      accounts: accounts ?? _accounts,
                      value: value,
                      allLabel: all,
                      onChanged: chosen.add))));
      await _tap(t, find.byType(AccountPickerField));
    }

    testWidgets('Enter with nothing typed keeps the account', (t) async {
      await open(t, value: 'rent');
      expect(_marked(t), 'rent');
      await _enter(t);
      expect(search, findsNothing);
      expect(chosen, isEmpty);
      // The same where every account may be chosen, and after a word was
      // typed and taken back.
      await open(t, value: 'rent', all: 'All accounts');
      await t.enterText(search, 'cash');
      await t.pumpAndSettle();
      expect(_marked(t), kCashId);
      await t.tap(find.byTooltip('Clear'));
      await t.pumpAndSettle();
      expect(_marked(t), 'rent');
      await _enter(t);
      expect(chosen, isEmpty);
      await open(t, all: 'All accounts');
      expect(_marked(t), 'all');
      await _enter(t);
      expect(chosen, isEmpty);
    });

    testWidgets('Enter does nothing while no account is chosen', (t) async {
      await open(t);
      expect(_marked(t), '-');
      await _enter(t);
      expect(search, findsOneWidget);
      // A kind of account was looked at: still none was asked for.
      await t.tap(find.text('Expenses'));
      await t.pumpAndSettle();
      expect(_marked(t), '-');
      await _enter(t);
      expect(chosen, isEmpty);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pumpAndSettle();
      await _enter(t);
      expect(chosen, ['rent']);
    });

    testWidgets('a name typed in full is that account', (t) async {
      await open(t);
      await t.enterText(search, 'office rent');
      await t.pumpAndSettle();
      expect(_account('rent_advance'), findsOneWidget);
      expect(_marked(t), 'rent');
      await _enter(t);
      expect(chosen, ['rent']);
    });

    testWidgets('a word is looked for in the names before the headings',
        (t) async {
      for (final (typed, id) in const [
        // The till stands first and is under "Cash & Bank" too.
        ('bank', kBankId),
        ('test bank', _bankId),
        // "Assets" is the kind of every account above it.
        ('adv', 'advances'),
        // In no name: the first under that heading, as before.
        ('expense', 'rent'),
        // A whole code.
        ('rent_advance', 'rent_advance'),
      ]) {
        await open(t);
        await t.enterText(search, typed);
        await t.pumpAndSettle();
        expect(_marked(t), id, reason: typed);
        await _enter(t);
        expect(chosen, [id], reason: typed);
      }
    });

    testWidgets('of two accounts of one name none is taken', (t) async {
      await open(t, accounts: const [
        FinAccount(id: 'ar', name: 'Test Loans', type: AccountType.asset),
        FinAccount(id: 'ar2', name: 'Test Loans', type: AccountType.asset),
      ]);
      await t.enterText(search, 'test loans');
      await t.pumpAndSettle();
      expect(_marked(t), '-');
      await _enter(t);
      expect(chosen, isEmpty);
      expect(search, findsOneWidget);
      // Their codes tell them apart.
      await t.enterText(search, 'ar2');
      await t.pumpAndSettle();
      await _enter(t);
      expect(chosen, ['ar2']);
    });

    testWidgets('a mouse at rest does not move the mark, a moving one does',
        (t) async {
      await open(t);
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: t.getCenter(_account(_bankId)));
      addTearDown(mouse.removePointer);
      await t.pumpAndSettle();
      await t.enterText(search, 'a');
      await t.pumpAndSettle();
      expect(_marked(t), kCashId);
      await mouse.moveTo(t.getCenter(_account(kBankId)));
      await t.pumpAndSettle();
      expect(_marked(t), kBankId);
    });

    testWidgets('the account chosen is in sight in a long chart', (t) async {
      final many = [
        for (var i = 1; i <= 90; i++)
          FinAccount(
              id: 'x$i',
              name: 'Test account $i',
              type: AccountType.values[(i - 1) ~/ 18]),
      ];
      for (final id in ['x1', 'x50', 'x90']) {
        await open(t, value: id, accounts: many);
        expect(_marked(t), id);
        expect(_account(id).hitTestable(), findsOneWidget, reason: id);
        await _enter(t);
      }
    });
  });

  testWidgets('a name typed in full is that account, not a longer one',
      (t) async {
    final chosen = <String>[];
    await _pump(
        t,
        Center(
            child: SizedBox(
                width: 400,
                child: SearchPickerField(
                    label: 'Account',
                    value: '',
                    options: const [
                      PickOption('A8', 'Test Travels Lahore'),
                      PickOption('C8', 'Test Travels'),
                    ],
                    onChanged: chosen.add))));
    await _tap(t, find.byType(SearchPickerField));
    await t.enterText(_key('picker-search'), 'test travels');
    await t.pumpAndSettle();
    await _enter(t);
    expect(chosen, ['C8']);
  });
}
