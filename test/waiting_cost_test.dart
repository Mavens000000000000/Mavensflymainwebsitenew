// A vendor cost that waits for approval counts nowhere. Corrected or
// removed by the CEO, its reversal counted all the same: the vendor was
// owed 10,000 instead of 250,000, or stood at minus 240,000. The same came
// of a bill that had been voided meanwhile and was taken back once more,
// and of a bill approved or voided without the entry that took it back.
// And two desks at a time did it: one had the question on the screen, or an
// old list, while the other changed the cost.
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
    show VouchersScreen, showVoucherDetail;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart'
    show EntryDateButton;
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

/// The writer of a desk whose list is up to date.
FirestoreInvoiceCostWriter _desk2(MemStore store) =>
    FirestoreInvoiceCostWriter(FirebaseFirestore.instance, _ceo,
        ledger: () => _txns(store));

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
/// or on no line, which the window says in the bill.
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
    note: line
        ? costLineTag(0, _invoice.items.first.title)
        : 'For the whole invoice — Extra beds');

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
    await t.runAsync(() => _desk2(store).post(
        _bill(approved: approved, line: line),
        logAs: 'Cost posted'));
    return 'finTxns/${costDocId('$_number-COST-1')}';
  }

  /// Another desk makes the standing cost [to], or removes it: the CEO's,
  /// or a clerk's who may not approve.
  Future<void> elsewhere(WidgetTester t,
      {num? to, bool approver = true, bool line = true}) async {
    final txns = _txns(store);
    final old = standingCostBills(txns)[_number]!.single;
    final by = approver ? 'other@example.test' : 'clerk@example.test';
    await t.runAsync(() => _desk2(store).post(
        to == null
            ? buildCostReversal(old,
                by: by, approved: approver, now: DateTime.now())
            : CorrectedCost(
                buildCostBill(
                    invoice: _invoice,
                    n: nextCostNumber(_number, txns),
                    vendorId: _desk.id,
                    vendorName: _desk.name,
                    service: 'hotels',
                    amountPkr: to,
                    by: by,
                    approved: approver,
                    now: DateTime.now(),
                    note: line
                        ? costLineTag(0, _invoice.items.first.title)
                        : 'For the whole invoice — Extra beds'),
                replaces: old),
        logAs: 'on another desk'));
  }

  group('the CEO, on a cost that waits for approval,', () {
    testWidgets('corrects it: the vendor is owed the new sum', (t) async {
      await posted(t);
      expect(_owed(store), 0);
      await _window(t, store);
      await _press(t, 'cost-line-edit-0');
      await _correct(t);
      expect(_entries(store), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(_owed(store), 250000);
    });

    testWidgets('removes it: the vendor is owed nothing', (t) async {
      await posted(t);
      await _window(t, store);
      await _remove(t, 'cost-line-remove-0');
      expect(_entries(store), ['COST-1', 'COST-1-REV']);
      expect(_owed(store), 0);
    });

    // The rules take no change to an entry of a closed month, so the old
    // bill cannot be approved: both halves of it wait, and count nowhere.
    // Pressed in the register they are refused with the reason, not asked.
    testWidgets('corrects one of a month that has been closed since',
        (t) async {
      final doc = await posted(t);
      store.docs[doc] = {
        ...store.docs[doc]!,
        'date': '2026-11-20T07:00:00.000Z',
      };
      const closed = '2026-11-30T19:00:00.000Z';
      store.docs['settings/books'] = {'closedUntilIso': closed};
      store.refuse = (path, was, now, stored) => path.startsWith('finTxns/') &&
              [?was, ?now].any((m) => '${m['date']}'.compareTo(closed) < 0)
          ? 'permission-denied'
          : null;
      await _window(t, store);
      await _press(t, 'cost-line-edit-0');
      t
          .widget<EntryDateButton>(find.byKey(const ValueKey('cost-date')))
          .onPicked(DateTime(2026, 12, 22));
      await _correct(t);
      expect(_error(t), '');
      expect(_entries(store), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
      expect(_owed(store), 250000);
      await _show(t, store, const VouchersScreen());
      await _press(t, 'voucher-approve-${doc.split('/').last}-REV');
      expect(find.byType(AlertDialog), findsNothing);
      expect(
          find.textContaining('both wait for approval, and $_number-COST-1 '
              'cannot be approved now: its month is closed'),
          findsOneWidget);
      expect(_entries(store), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
      expect(_owed(store), 250000);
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
            writer: _desk2(store),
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
      expect(_entries(store), ['COST-1', 'COST-1-REV', 'COST-2']);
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
    store.blocks = (path, data) => path.endsWith('COST-2');
    Object? failed;
    await t.runAsync(() => postServiceCostLinks(
          writer: _desk2(store),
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
    store.blocks = null;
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
    await elsewhere(t, to: 250000, line: false);
    _behind = false;
    store.changes.add(null);
    await _settle(t);
    await _press(t, 'cost-post');
    expect(
        _error(t),
        allOf(contains('$_number-COST-1, sent before without an answer'),
            contains('cancelled or changed since')));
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
            allOf(contains('cancelled by $_number-COST-1-REV'),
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
        expect(
            await _answer(t, 'Void both'),
            allOf(contains('was cancelled by $_number-COST-1-REV'),
                contains('balance does not change')));
        expect(_entries(store), ['COST-1 void', 'COST-1-REV void']);
        expect(_owed(store), 0);
      });
    }
  });

  // One desk has the question on the screen while the other one acts.
  group('while the question is open on one desk:', () {
    String key(String act, {bool back = false}) =>
        'voucher-$act-${costDocId('$_number-COST-1')}${back ? '-REV' : ''}';

    for (final (what, to, owed) in [
      ('removes', null, 0),
      ('corrects', 250000, 250000),
    ]) {
      for (final lags in [false, true]) {
        testWidgets(
            'the CEO $what the waiting cost, and it is approved '
            '${lags ? 'from an old list' : 'from the open question'}',
            (t) async {
          await posted(t);
          await _show(t, store, const VouchersScreen());
          if (lags) {
            _behind = true;
            await elsewhere(t, to: to);
          }
          await _press(t, key('approve'));
          if (!lags) await elsewhere(t, to: to);
          await _answer(t, 'Approve');
          expect(find.textContaining('does not wait for approval any more'),
              findsOneWidget);
          expect(_entries(store).where((e) => e.contains('waits')), isEmpty);
          expect(_owed(store), owed);
        });
      }

      testWidgets('a clerk $what the waiting cost, and nothing is approved',
          (t) async {
        await posted(t);
        await _show(t, store, const VouchersScreen());
        await _press(t, key('approve'));
        await elsewhere(t, to: to, approver: false);
        await _answer(t, 'Approve');
        expect(find.textContaining('changed on another desk'), findsOneWidget);
        expect(_entries(store).every((e) => e.contains('waits')), isTrue);
        expect(_owed(store), 0);
        // Asked again, the question is about all of it.
        await _press(t, key('approve'));
        await _answer(t, to == null ? 'Approve both' : 'Approve all 3');
        expect(_owed(store), owed);
      });

      testWidgets('the cost is voided after another desk $what it: nothing is '
          'voided', (t) async {
        await posted(t, approved: true);
        await _show(t, store, const VouchersScreen());
        await _press(t, key('void'));
        await elsewhere(t, to: to);
        await _answer(t, 'Void entry');
        expect(find.textContaining('changed on another desk'), findsOneWidget);
        expect(_entries(store).where((e) => e.contains('void')), isEmpty);
        expect(_owed(store), owed);
      });
    }

    testWidgets('a reversal whose bill was voided is not approved', (t) async {
      final doc = await posted(t, approved: true);
      await elsewhere(t, approver: false);
      expect(_owed(store), 240000);
      store.docs[doc] = {...store.docs[doc]!, 'voided': true};
      await _show(t, store, const VouchersScreen());
      await _press(t, key('approve', back: true));
      expect(
          find.textContaining('$_number-COST-1 was voided, so there is '
              'nothing left'),
          findsOneWidget);
      expect(_owed(store), 0);
      await _press(t, key('void', back: true));
      await _answer(t, 'Void entry');
      expect(_entries(store), ['COST-1 void', 'COST-1-REV void']);
      expect(_owed(store), 0);
    });
  });

  group('a cost and its reversal, voided together:', () {
    Future<void> undo(WidgetTester t, {bool back = false}) async {
      final id = '${costDocId('$_number-COST-1')}${back ? '-REV' : ''}';
      final txn = _txns(store).firstWhere((x) => x.id == id);
      await _show(
          t,
          store,
          Builder(
              builder: (context) => TextButton(
                  onPressed: () => showVoucherDetail(context, txn),
                  child: const Text('open the entry'))));
      await t.tap(find.text('open the entry'));
      await _settle(t);
      await _press(t, 'voucher-detail-unvoid');
    }

    Future<void> voided(WidgetTester t) async {
      await posted(t, approved: true);
      await elsewhere(t);
      for (final e in store.col('finTxns')) {
        store.docs[e.key] = {...e.value, 'voided': true};
      }
      expect(_owed(store), 0);
    }

    testWidgets('the bill is brought back with its reversal', (t) async {
      await voided(t);
      await undo(t);
      final words = await _answer(t, 'Bring back both');
      expect(words, contains("The vendor's balance does not change."));
      expect(words, contains('The vendor is owed Rs 240,000 more.'));
      expect(_entries(store), ['COST-1', 'COST-1-REV']);
      expect(_owed(store), 0);
    });

    // As the fault left them: the reversal had counted, the bill had not.
    testWidgets('the bill comes back approved when its reversal was',
        (t) async {
      await voided(t);
      final doc = 'finTxns/${costDocId('$_number-COST-1')}';
      store.docs[doc] = {...store.docs[doc]!, 'approved': false};
      await undo(t, back: true);
      await _answer(t, 'Bring back both');
      expect(_entries(store), ['COST-1', 'COST-1-REV']);
      expect(_owed(store), 0);
    });

    testWidgets('the reversal is never brought back alone', (t) async {
      await voided(t);
      await undo(t, back: true);
      await _answer(t, 'Bring back both');
      expect(_entries(store), ['COST-1', 'COST-1-REV']);
      expect(_owed(store), 0);
    });

    testWidgets('the cost alone is owed again, and can be taken out again',
        (t) async {
      await voided(t);
      await undo(t);
      await _answer(t, 'Only the cost');
      expect(_entries(store), ['COST-1', 'COST-1-REV void']);
      expect(_owed(store), 240000);
      await _window(t, store);
      await _remove(t, 'cost-line-remove-0');
      expect(_error(t), contains('Un-void $_number-COST-1-REV in Vouchers'));
      expect(_owed(store), 240000);
      await undo(t, back: true);
      expect(await _answer(t, 'Un-void entry'),
          contains('The vendor is owed Rs 240,000 less.'));
      expect(_entries(store), ['COST-1', 'COST-1-REV']);
      expect(_owed(store), 0);
    });
  });

  // Desk A has a cost on no line open with Edit; desk B corrects or removes
  // it. "Add cost" on the hotel then posted what the form still held.
  for (final to in [250000, null]) {
    testWidgets(
        'a cost ${to == null ? 'removed' : 'corrected'} on another desk is '
        'not posted from the form that still held it', (t) async {
      await posted(t, approved: true, line: false);
      await _window(t, store);
      await _press(t, 'cost-edit-$_number-COST-1');
      await elsewhere(t, to: to, line: false);
      await _settle(t);
      await _press(t, 'cost-line-0');
      expect(_error(t), contains('$_number-COST-1 was changed or cancelled'));
      await _press(t, 'cost-post');
      expect(_error(t), 'Choose the vendor.');
      expect(_entries(store).where((e) => !e.contains('REV')),
          ['COST-1', if (to != null) 'COST-2']);
      expect(_owed(store), to ?? 0);
    });

    testWidgets(
        'a cost ${to == null ? 'removed' : 'corrected'} on another desk is '
        'not changed again', (t) async {
      await posted(t, approved: true);
      await _window(t, store);
      await _press(t, 'cost-line-edit-0');
      _behind = true;
      await elsewhere(t, to: to);
      await _correct(t, to: '65000');
      expect(_error(t), contains('$_number-COST-1 was changed or cancelled'));
      _behind = false;
      store.changes.add(null);
      await _settle(t);
      await _press(t, 'cost-post');
      expect(_error(t),
          '$_number-COST-1 was changed or cancelled meanwhile. Nothing was '
          'changed.');
      expect(_owed(store), to ?? 0);
    });
  }

  // A clerk who may not approve corrects a cost that counts: the old one is
  // owed until an approver has seen it, and then only the last one is.
  group('a counted cost that a clerk has corrected:', () {
    for (final line in [true, false]) {
      final where = line ? 'on the line' : 'on no line';

      Future<void> twice(WidgetTester t) async {
        await posted(t, approved: true, line: line);
        await elsewhere(t, to: 250000, approver: false, line: line);
        expect(_entries(store), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
        expect(_owed(store), 240000);
      }

      testWidgets('$where, the CEO corrects it once more', (t) async {
        await twice(t);
        await _window(t, store);
        await _press(
            t, line ? 'cost-line-edit-0' : 'cost-edit-$_number-COST-2');
        await t.enterText(
            find.byKey(const ValueKey('cost-amount')), '260000');
        await _settle(t);
        await _press(t, 'cost-post');
        expect(
            await _answer(t, 'Save change'),
            contains('$_number-COST-1-REV still waits for approval and is '
                'approved with it.'));
        expect(_entries(store),
            ['COST-1', 'COST-1-REV', 'COST-2', 'COST-2-REV', 'COST-3']);
        expect(_owed(store), 260000);
      });

      testWidgets('$where, the CEO removes it', (t) async {
        await twice(t);
        await _window(t, store);
        await _remove(t,
            line ? 'cost-line-remove-0' : 'cost-reverse-$_number-COST-2');
        expect(_entries(store),
            ['COST-1', 'COST-1-REV', 'COST-2', 'COST-2-REV']);
        expect(_owed(store), 0);
      });

      for (final which in ['COST-1-REV', 'COST-2']) {
        testWidgets('$where, the CEO approves $which in the register',
            (t) async {
          await twice(t);
          await _show(t, store, const VouchersScreen());
          await _press(
              t, 'voucher-approve-${costDocId('$_number-$which')}');
          expect(
              await _answer(t, 'Approve both'),
              allOf(
                  contains('$_number-COST-1, Rs 240,000, was cancelled by '
                      '$_number-COST-1-REV.'),
                  contains('$_number-COST-2, Rs 250,000, took the place of '
                      '$_number-COST-1.'),
                  contains('The vendor is owed Rs 10,000 more.')));
          expect(_entries(store), ['COST-1', 'COST-1-REV', 'COST-2']);
          expect(_owed(store), 250000);
        });
      }
    }

    // Removed by the clerk, and entered anew by the CEO on the same line.
    testWidgets('a new cost on the line settles the removal that waits',
        (t) async {
      await posted(t, approved: true);
      await elsewhere(t, approver: false);
      expect(_owed(store), 240000);
      await t.runAsync(() => postServiceCostLinks(
            writer: _desk2(store),
            invoice: _invoice,
            invoiceId: _invoice.id,
            costs: [(link: _changed, lineIndex: 0)],
            existingTxns: _txns(store),
            by: 'ceo@example.test',
            approved: true,
          ));
      expect(_entries(store), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(_owed(store), 250000);
    });
  });

  group('a cost sent without an answer, and voided elsewhere,', () {
    Future<String> sent(WidgetTester t) async {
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
      return store.col('finTxns').single.key;
    }

    void hears() {
      _behind = false;
      store.changes.add(null);
    }

    testWidgets('is not posted again', (t) async {
      final doc = await sent(t);
      store.docs[doc] = {...store.docs[doc]!, 'voided': true};
      hears();
      await _settle(t);
      await _press(t, 'cost-post');
      expect(_error(t), contains('went into the ledger and was cancelled'));
      expect(_entries(store), ['COST-1 void']);
      expect(_owed(store), 0);
    });

    testWidgets('is not changed', (t) async {
      final doc = await sent(t);
      await t.enterText(find.byKey(const ValueKey('cost-amount')), '250000');
      hears();
      await _settle(t);
      await _press(t, 'cost-post');
      store.docs[doc] = {...store.docs[doc]!, 'voided': true};
      await _answer(t, 'Save change');
      expect(_error(t),
          '$_number-COST-1 was voided meanwhile. Nothing was changed.');
      expect(_entries(store), ['COST-1 void']);
      expect(_owed(store), 0);
    });
  });

  test('a refused cost is told in words wherever it is shown', () {
    expect('${const CostPostRefused('Nothing was posted.')}',
        'Nothing was posted.');
  });
}
