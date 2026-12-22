// A vendor cost that waits for approval counts nowhere. Corrected or
// removed by the CEO, its reversal counted all the same: the vendor was
// owed 10,000 instead of 250,000, or stood at minus 240,000. The same came
// of a bill that had been voided meanwhile and was taken back once more,
// and of a bill approved or voided without the entry that took it back.
//
// The REAL costs window, the REAL cost writer and the REAL Vouchers
// register run over an in-memory Firestore (support/mem_firestore_costs);
// every case reads back finTxns. Made-up names only.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show VouchersScreen;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'support/mem_firestore_costs.dart';

const _desk = Party(
    id: 'VE-A',
    name: 'ZZ Test Desk',
    type: 'vendor',
    services: ['hotels', 'umrah']);
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
    enabled: true,
    perms: {},
    permsConfigured: true);
const _number = 'MF-INV-261222-0001';

final _invoice = InvoiceDoc(
    id: 'id-1',
    number: _number,
    customerName: 'Sample Agency',
    phone: '',
    dept: 'hotels',
    partyType: 'b2b',
    createdBy: 'staff@example.test',
    items: [
      hotelLine(
          hotel: 'ZZ Test Makkah Hotel',
          city: 'Makkah',
          checkIn: DateTime(2027, 1, 10),
          checkOut: DateTime(2027, 1, 20),
          rooms: 2,
          guests: 4,
          ratePerNightPkr: 20000),
    ]);

final _writer = FirestoreInvoiceCostWriter(FirebaseFirestore.instance, _ceo);

List<FinTxn> _txns(MemStore store) => [
      for (final e in store.col('finTxns'))
        FinTxn.fromMap(e.key.split('/').last, e.value),
    ];

/// What the books say the vendor is owed: approved entries, none voided.
num _owed(MemStore store) => _txns(store)
    .where((x) => isLiveTxn(x) && x.partyId == _desk.id)
    .fold<num>(
        0,
        (s, x) =>
            s +
            (isPayableControl(x.creditAccountId) ? x.amountPkr : 0) -
            (isPayableControl(x.debitAccountId) ? x.amountPkr : 0));

/// `COST-1 waits`, `COST-1-REV`, `COST-2 void`: every entry and its state.
List<String> _entries(MemStore store) => [
      for (final x in _txns(store))
        '${x.refNo.substring(x.refNo.indexOf('COST'))}'
            '${x.voided ? ' void' : x.approved ? '' : ' waits'}',
    ]..sort();

/// The cost of 240,000 a clerk who may not approve has posted, on line 1
/// or on no line.
FinTxn _bill({bool approved = false, bool line = true}) => buildCostBill(
    invoice: _invoice,
    n: 1,
    vendorId: _desk.id,
    vendorName: _desk.name,
    service: 'hotels',
    amountPkr: 240000,
    by: 'clerk@example.test',
    approved: approved,
    now: DateTime(2026, 12, 21, 11),
    note: line ? costLineTag(0, _invoice.items.first.title) : 'Extra beds');

/// The same cost made 250,000 on the invoice form.
const ServiceCostLink _changed = (
  vendorId: 'VE-A',
  vendorName: 'ZZ Test Desk',
  service: 'hotels',
  currency: 'PKR',
  fxAmount: 250000,
  fxRate: 1,
  amountPkr: 250000,
  persons: 4,
  perPersonFx: 62500,
  perPersonPkr: 62500,
  perVehicle: false,
  working: '',
);

/// True while the list behind the window lags.
var _behind = false;

Stream<List<FinTxn>> _ledger(MemStore store) async* {
  yield _txns(store);
  await for (final _ in store.changes.stream) {
    if (!_behind) yield _txns(store);
  }
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

class _Repo extends AdminRepo {
  _Repo() : super(null);
}

class _Fx extends FxApi {
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, missing: true, canOverride: true);
}

Future<void> _show(WidgetTester t, MemStore store, Widget child) async {
  _behind = false;
  t.view.physicalSize = const Size(1440, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      adminRepoProvider.overrideWithValue(_Repo()),
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWith(
          (ref) => const FinanceUser(email: 'ceo@example.test', admin: true)),
      finAccountsProvider.overrideWith((ref) => Stream.value(const [
            FinAccount(
                id: kAccountsPayableId,
                name: 'Payable - Vendors',
                type: AccountType.liability),
          ])),
      finTxnsProvider.overrideWith((ref) => _ledger(store)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_desk])),
      invoicesProvider.overrideWith((ref) => Stream.value(const [])),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
      fxApiProvider.overrideWithValue(_Fx()),
      fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
      invoiceCostWriterProvider.overrideWithValue(_writer),
      costBooksProvider.overrideWithValue(() async => const Books()),
    ],
    child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: child)),
  ));
  await _settle(t);
}

Future<void> _window(WidgetTester t, MemStore store) =>
    _show(t, store, InvoiceCostsDialog(invoice: _invoice));

Future<void> _press(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

/// Answers the question on screen with [yes], and gives its words.
Future<String> _answer(WidgetTester t, String yes) async {
  final question = find.byType(AlertDialog).last;
  final words = [
    for (final w in t.widgetList<Text>(
        find.descendant(of: question, matching: find.byType(Text))))
      w.data ?? '',
  ].join(' / ');
  await t.tap(find.descendant(of: question, matching: find.text(yes)).last);
  await _settle(t);
  return words;
}

Future<void> _correct(WidgetTester t, {String to = '250000'}) async {
  await t.enterText(find.byKey(const ValueKey('cost-amount')), to);
  await _settle(t);
  await _press(t, 'cost-post');
  if (find.byType(AlertDialog).evaluate().length > 1) {
    await _answer(t, 'Save change');
  }
}

Future<void> _remove(WidgetTester t, String key) async {
  await _press(t, key);
  await _answer(t, 'Remove cost');
}

String _error(WidgetTester t) {
  final f = find.byKey(const ValueKey('cost-error'));
  return f.evaluate().isEmpty ? '' : t.widget<Text>(f).data ?? '';
}

void main() {
  late MemStore store;
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  /// The clerk's cost is in the ledger; its document.
  Future<String> posted(WidgetTester t,
      {bool approved = false, bool line = true}) async {
    await t.runAsync(() => _writer.post(_bill(approved: approved, line: line),
        logAs: 'Cost posted'));
    return 'finTxns/${costDocId('$_number-COST-1')}';
  }

  group('the CEO, on a cost that waits for approval,', () {
    testWidgets('corrects it: the vendor is owed the new sum', (t) async {
      await posted(t);
      expect(_owed(store), 0);
      await _window(t, store);
      await _press(t, 'cost-line-edit-0');
      await _correct(t);
      expect(_entries(store), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
      expect(_owed(store), 250000);
    });

    testWidgets('removes it: the vendor is owed nothing', (t) async {
      await posted(t);
      await _window(t, store);
      await _remove(t, 'cost-line-remove-0');
      expect(_entries(store), ['COST-1 waits', 'COST-1-REV waits']);
      expect(_owed(store), 0);
    });

    // The list of the window may lag: what counts is the bill as it stands
    // in the ledger at that moment.
    testWidgets('corrects it just after it was approved', (t) async {
      final doc = await posted(t);
      await _window(t, store);
      await _press(t, 'cost-line-edit-0');
      _behind = true;
      store.docs[doc] = {...store.docs[doc]!, 'approved': true};
      await _correct(t);
      expect(_entries(store), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(_owed(store), 250000);
    });

    testWidgets('removes it just after it was approved', (t) async {
      final doc = await posted(t);
      await _window(t, store);
      _behind = true;
      store.docs[doc] = {...store.docs[doc]!, 'approved': true};
      await _remove(t, 'cost-line-remove-0');
      expect(_owed(store), 0);
    });

    testWidgets('changes it on the invoice form', (t) async {
      await posted(t);
      await t.runAsync(() => postServiceCostLinks(
            writer: _writer,
            invoice: _invoice,
            invoiceId: _invoice.id,
            costs: [
              (
                link: _changed,
                lineIndex: 0
              ),
            ],
            existingTxns: _txns(store),
            by: 'ceo@example.test',
            approved: true,
          ));
      expect(_entries(store), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
      expect(_owed(store), 250000);
    });
  });

  group('a cost voided on another screen meanwhile', () {
    for (final approved in [true, false]) {
      final was = approved ? 'approved' : 'waiting';
      testWidgets('($was) is not corrected on top', (t) async {
        final doc = await posted(t, approved: approved);
        await _window(t, store);
        await _press(t, 'cost-line-edit-0');
        _behind = true;
        store.docs[doc] = {...store.docs[doc]!, 'voided': true};
        await _correct(t);
        expect(_error(t),
            '$_number-COST-1 was voided meanwhile. Nothing was changed.');
        expect(_entries(store), ['COST-1 void']);
        expect(_owed(store), 0);
      });

      testWidgets('($was) is not taken back once more', (t) async {
        final doc = await posted(t, approved: approved);
        await _window(t, store);
        _behind = true;
        store.docs[doc] = {...store.docs[doc]!, 'voided': true};
        await _remove(t, 'cost-line-remove-0');
        expect(_entries(store), ['COST-1 void']);
        expect(_owed(store), 0);
      });
    }
  });

  // The invoice form took the old bill back in one write and posted the new
  // one in another: with the second refused, the vendor was owed nothing.
  testWidgets('on the invoice form a new bill the ledger refuses leaves the '
      'old one standing', (t) async {
    await posted(t, approved: true);
    store.refuses = (path, data) => path.endsWith('COST-2');
    Object? failed;
    await t.runAsync(() => postServiceCostLinks(
          writer: _writer,
          invoice: _invoice,
          invoiceId: _invoice.id,
          costs: [
            (
              link: _changed,
              lineIndex: 0
            ),
          ],
          existingTxns: _txns(store),
          by: 'ceo@example.test',
          approved: true,
        ).then<void>((_) {}, onError: (Object e) => failed = e));
    store.refuses = null;
    expect(failed, isNotNull);
    expect(_entries(store), ['COST-1']);
    expect(_owed(store), 240000);
  });

  testWidgets('a cost on no line, opened with Edit and then removed: the form '
      'closes, and Add cost on the hotel posts a new one', (t) async {
    await posted(t, approved: true, line: false);
    await _window(t, store);
    await _press(t, 'cost-edit-$_number-COST-1');
    expect(find.text('Save change'), findsOneWidget);
    await _remove(t, 'cost-reverse-$_number-COST-1');
    expect(find.byKey(const ValueKey('cost-post')), findsNothing);
    await _press(t, 'cost-line-0');
    expect(find.widgetWithText(FilledButton, 'Post cost'), findsOneWidget);
    await t.tap(find.byWidgetPredicate(
        (w) => w is SearchPickerField && '${w.key}'.contains('cost-vendor')));
    await _settle(t);
    await t.tap(find.text(_desk.name).last);
    await _settle(t);
    await t.tap(find.text('Total'));
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '200000');
    await _settle(t);
    await _press(t, 'cost-post');
    await _answer(t, 'Post cost');
    expect(_error(t), '');
    expect(_entries(store), ['COST-1', 'COST-1-REV', 'COST-2']);
    expect(_owed(store), 200000);
  });

  testWidgets('a cost sent without an answer, changed on another screen '
      'since, is not posted again', (t) async {
    await _window(t, store);
    await _press(t, 'cost-other');
    await t.tap(find.byWidgetPredicate(
        (w) => w is SearchPickerField && '${w.key}'.contains('cost-vendor')));
    await _settle(t);
    await t.tap(find.text(_desk.name).last);
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '240000');
    await _settle(t);
    _behind = true;
    store.wire.addAll(noAnswer);
    await _press(t, 'cost-post');
    await _answer(t, 'Post cost');
    expect(_error(t), contains('may have gone through already'));
    // The other desk makes it 250,000, and then the list catches up.
    final sent = _txns(store).single;
    await t.runAsync(() => _writer.post(
        CorrectedCost(
            buildCostBill(
                invoice: _invoice,
                n: 2,
                vendorId: _desk.id,
                vendorName: _desk.name,
                service: 'hotels',
                amountPkr: 250000,
                by: 'other@example.test',
                approved: true,
                now: DateTime.now()),
            replaces: sent),
        logAs: 'corrected on another screen'));
    _behind = false;
    store.changes.add(null);
    await _settle(t);
    await _press(t, 'cost-post');
    expect(
        _error(t),
        allOf(contains('$_number-COST-1, sent before without an answer'),
            contains('taken back or changed since')));
    expect(_entries(store), ['COST-1', 'COST-1-REV', 'COST-2']);
    expect(_owed(store), 250000);
  });

  // The Vouchers register: a bill and the entry that took it back.
  group('a cost taken back, in the Vouchers register:', () {
    /// The bill and its reversal, each approved or waiting.
    Future<void> pair(WidgetTester t,
        {required bool bill, required bool back}) async {
      final doc = await posted(t, approved: bill);
      final rev = buildCostReversal(_txns(store).single,
          by: 'ceo@example.test', approved: true, now: DateTime(2026, 12, 22));
      store.docs['$doc-REV'] = {...rev.toMap(), 'approved': back};
      await _show(t, store, const VouchersScreen());
    }

    String key(String act, {bool back = false}) =>
        'voucher-$act-${costDocId('$_number-COST-1')}${back ? '-REV' : ''}';

    for (final back in [false, true]) {
      testWidgets(
          'approving the ${back ? 'reversal' : 'bill'} approves both',
          (t) async {
        await pair(t, bill: false, back: false);
        await _press(t, key('approve', back: back));
        expect(
            await _answer(t, 'Approve both'),
            allOf(contains('taken back by $_number-COST-1-REV'),
                contains('balance does not change')));
        expect(_entries(store), ['COST-1', 'COST-1-REV']);
        expect(_owed(store), 0);
      });
    }

    // How the fault left the books: the reversal counts, the bill waits.
    testWidgets('a bill that still waits beside its counted reversal is '
        'approved by itself, and the vendor stands at nothing', (t) async {
      await pair(t, bill: false, back: true);
      expect(_owed(store), -240000);
      await _press(t, key('approve'));
      await _answer(t, 'Approve');
      expect(_entries(store), ['COST-1', 'COST-1-REV']);
      expect(_owed(store), 0);
    });

    for (final approved in [true, false]) {
      testWidgets(
          'voiding the ${approved ? 'approved' : 'waiting'} bill voids both',
          (t) async {
        await pair(t, bill: approved, back: approved);
        await _press(t, key('void'));
        expect(await _answer(t, 'Void both'),
            contains('was taken back before by $_number-COST-1-REV'));
        expect(_entries(store), ['COST-1 void', 'COST-1-REV void']);
        expect(_owed(store), 0);
      });
    }
  });
}
