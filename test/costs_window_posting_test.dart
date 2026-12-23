// "Costs and vendors": what reaches the ledger when something is in the
// way. When the answer to a cost was lost, the window said "Nothing was
// posted" and the next press posted a second bill for the same cost. A
// correction is two entries (the old bill taken back, the new one
// posted); when only the first one got through, the vendor was owed
// nothing, and when its answer was lost every further press was refused.
//
// The REAL window and the REAL cost writer run over an in-memory
// Firestore (support/mem_firestore_costs.dart) that loses writes and
// answers, as in hotel_cost_carried_test.dart; every case reads back
// finTxns.
import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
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
    services: ['hotels', 'visas', 'transport', 'ticketing', 'umrah']);
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
    enabled: true,
    perms: {},
    permsConfigured: true);

String _number(int n) => 'MF-INV-261222-${'$n'.padLeft(4, '0')}';

InvoiceDoc _invoice(int n, List<InvoiceItem> items, {String dept = 'hotels'}) =>
    InvoiceDoc(
        id: 'id-$n',
        number: _number(n),
        customerName: 'Sample Agency',
        phone: '',
        dept: dept,
        partyType: 'b2b',
        createdBy: 'staff@example.test',
        items: items);

InvoiceItem _hotel(String city, {int nights = 10, int rooms = 2}) => hotelLine(
    hotel: 'ZZ Test $city Hotel',
    city: city,
    checkIn: DateTime(2027, 1, 10),
    checkOut: DateTime(2027, 1, 10 + nights),
    rooms: rooms,
    guests: 4,
    ratePerNightPkr: 20000);

InvoiceItem _visa(int travellers) => visaLine(
    visaType: 'Umrah', country: 'Saudia', travellers: travellers, feePkr: 1);

/// The real writer over the in-memory database, with no list behind it: it
/// settles no earlier cost.
final _writer = FirestoreInvoiceCostWriter(FirebaseFirestore.instance, _ceo,
    ledger: () => const []);

List<FinTxn> _txns(MemStore store) => [
      for (final e in store.col('finTxns'))
        FinTxn.fromMap(e.key.split('/').last, e.value),
    ];

/// True while the list behind the window lags: it shows the ledger as it
/// was, until [_catchUp].
var _behind = false;

/// The ledger behind the window, again after every commit.
Stream<List<FinTxn>> _ledger(MemStore store) async* {
  yield _txns(store);
  await for (final _ in store.changes.stream) {
    if (!_behind) yield _txns(store);
  }
}

/// Rounds of waiting after every step; the sweep takes fewer.
var _rounds = 4;

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < _rounds; i++) {
    await t.runAsync(
        () => Future<void>.delayed(Duration(milliseconds: 5 * _rounds)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

/// The list shows the ledger as it is now.
Future<void> _catchUp(WidgetTester t, MemStore store) async {
  _behind = false;
  store.changes.add(null);
  await _settle(t);
}

/// What nobody waited for any longer reaches the ledger.
Future<void> _arrive(WidgetTester t, MemStore store) async {
  while (store.underWay.isNotEmpty) {
    await store.underWay.removeAt(0)();
  }
  await _settle(t);
}

/// The window that is open: the first, the second...
final _nth = ValueNotifier(1);

/// The window is closed, and opened again in the same console.
Future<void> _openAgain(WidgetTester t) async {
  _nth.value++;
  await _settle(t);
}

/// Opens the window; with [behind] its list stays as it is now.
Future<void> _open(WidgetTester t, MemStore store, InvoiceDoc invoice,
    {bool behind = false, Future<Books> Function()? books}) async {
  _behind = false;
  t.view.physicalSize = const Size(1280, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWith(
          (ref) => const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => _ledger(store)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_desk])),
      invoiceCostWriterProvider.overrideWithValue(_writer),
      costBooksProvider.overrideWithValue(books ?? () async => const Books()),
    ],
    child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
            body: ValueListenableBuilder(
                valueListenable: _nth,
                builder: (context, n, _) =>
                    InvoiceCostsDialog(key: ValueKey(n), invoice: invoice)))),
  ));
  await _settle(t);
  _behind = behind;
}

Future<void> _press(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

Future<void> _vendor(WidgetTester t) async {
  await t.tap(find.byWidgetPredicate(
      (w) => w is SearchPickerField && '${w.key}'.contains('cost-vendor')));
  await _settle(t);
  await t.tap(find.text(_desk.name).last);
  await _settle(t);
}

Future<void> _type(WidgetTester t, String amount) async {
  await t.enterText(find.byKey(const ValueKey('cost-amount')), amount);
  await _settle(t);
}

/// Presses [key], reads the question asked, and answers yes; '' when
/// nothing was asked.
Future<String> _say(WidgetTester t, {String key = 'cost-post'}) async {
  await _press(t, key);
  final windows = find.byType(AlertDialog);
  if (windows.evaluate().length < 2) return '';
  final question = windows.last;
  final words = [
    for (final w in t.widgetList<Text>(
        find.descendant(of: question, matching: find.byType(Text))))
      w.data ?? '',
  ].join(' / ');
  await t.tap(
      find.descendant(of: question, matching: find.byType(FilledButton)));
  await _settle(t);
  return words;
}

/// Enters [amount] as the total of the stay on hotel line [line].
Future<void> _enterTotal(WidgetTester t, String amount, {int line = 0}) async {
  await _press(t, 'cost-line-$line');
  await _vendor(t);
  await t.tap(find.text('Total'));
  await _settle(t);
  await _type(t, amount);
}

/// Bills in [currency] at [rate].
Future<void> _currency(WidgetTester t, String currency, String rate) async {
  await _press(t, 'cost-currency');
  await t.tap(find.text(currency).last);
  await _settle(t);
  await t.enterText(find.byKey(const ValueKey('cost-rate')), rate);
  await _settle(t);
}

bool _has(String key) => find.byKey(ValueKey(key)).evaluate().isNotEmpty;
String _text(WidgetTester t, String key) =>
    _has(key) ? t.widget<Text>(find.byKey(ValueKey(key))).data ?? '' : '';
String _box(WidgetTester t) => t
    .widget<TextField>(find.byKey(const ValueKey('cost-amount')))
    .controller!
    .text;

/// `COST-1 240000` for each bill still standing, as every reader of the
/// ledger sees it.
List<String> _standing(MemStore store) => [
      for (final l in standingCostBills(_txns(store)).values)
        for (final b in l)
          '${b.refNo.substring(b.refNo.indexOf('COST'))} ${b.amountPkr}',
    ]..sort();

/// The same, with the line each one stands on.
List<String> _onLines(MemStore store) => [
      for (final l in standingCostBills(_txns(store)).values)
        for (final b in l)
          '${b.refNo.substring(b.refNo.indexOf('COST'))} ${b.amountPkr} '
              '${switch (costLineIndexOf(b.description)) {
            null => 'no line',
            final i => 'line ${i + 1}',
          }}',
    ]..sort();

/// The references of every entry written, in order.
List<String> _refs(MemStore store) => [
      for (final x in _txns(store)) x.refNo.substring(x.refNo.indexOf('COST')),
    ]..sort();

/// What the server does the moment an entry stands on the general payables
/// account: functions/party-accounts.js files it under 'ap_vendors'.
void _file(MemStore store) {
  var moved = false;
  for (final e in store.col('finTxns')) {
    for (final f in ['debitAccountId', 'creditAccountId']) {
      if (store.docs[e.key]![f] == 'ap') {
        store.docs[e.key] = {...store.docs[e.key]!, f: 'ap_vendors'};
        moved = true;
      }
    }
  }
  if (moved) store.changes.add(null);
}

void main() {
  late MemStore store;
  setUpAll(() async => store = await installMemFirestore());
  setUp(() {
    store.clear();
    final sub = store.changes.stream.listen((_) => _file(store));
    addTearDown(sub.cancel);
  });

  /// Enters [amount] for the hotel on line 1, or on no line.
  Future<void> enter(WidgetTester t, {required bool line, String? amount}) async {
    if (line) return _enterTotal(t, amount ?? '240000');
    await _press(t, 'cost-other');
    await _vendor(t);
    await _type(t, amount ?? '240000');
  }

  /// A posted cost of 240,000, opened again to be made 250,000.
  Future<InvoiceDoc> correct(WidgetTester t, int n,
      {bool line = true, bool behind = false}) async {
    final d = _invoice(n, [_hotel('Makkah'), _hotel('Madinah')]);
    await _open(t, store, d);
    await enter(t, line: line);
    await _say(t);
    expect(_standing(store), ['COST-1 240000']);
    await _open(t, store, d, behind: behind);
    await _press(t, line ? 'cost-line-edit-0' : 'cost-edit-${_number(n)}-COST-1');
    await _type(t, '250000');
    return d;
  }

  const places = [('a line', true), ('no line', false)];

  /// The form closed as it does after a cost: with [said], and no error.
  void closed(WidgetTester t, String said) {
    expect(find.text(said), findsOneWidget);
    expect(_text(t, 'cost-error'), '');
    expect(_has('cost-post'), isFalse);
  }

  final posted = 'Cost posted to ${_desk.name}.';

  // The window cannot know what became of a cost when no answer came. It
  // said "Nothing was posted" and took the next free number for the next
  // press: on no line, where no second cost is suspected, the vendor was
  // owed twice.
  group('a new cost whose answer is lost', () {
    for (final (place, line) in places) {
      /// The cost is entered and written, and no answer comes.
      Future<void> sent(WidgetTester t, int n, {bool behind = true}) async {
        await _open(t, store, _invoice(n, [_hotel('Makkah')]), behind: behind);
        await enter(t, line: line);
        store.wire.addAll(noAnswer);
        await _say(t);
        expect(_refs(store), ['COST-1']);
      }

      testWidgets('on $place: the next press finds it and posts nothing more',
          (t) async {
        await sent(t, 31);
        final said = _text(t, 'cost-error');
        expect(said, contains('may have gone through already'));
        expect(said, isNot(contains('Nothing was posted')));
        await _say(t);
        expect(_refs(store), ['COST-1']);
        expect(_standing(store), ['COST-1 240000']);
        closed(t, posted);
      });

      testWidgets('on $place: the list shows it, and the form closes by '
          'itself', (t) async {
        await sent(t, 38);
        expect(_has('cost-post'), isTrue);
        await _catchUp(t, store);
        closed(t, posted);
        // At once when the list is quicker than the error.
        store.clear();
        await sent(t, 39, behind: false);
        closed(t, posted);
      });

      testWidgets('on $place: the Firestore client asks again by itself, and '
          'it is posted at the first press', (t) async {
        await _open(t, store, _invoice(32, [_hotel('Makkah')]), behind: true);
        await enter(t, line: line);
        store.wire.addAll(askedAgain);
        await _say(t);
        expect(_refs(store), ['COST-1']);
        closed(t, posted);
      });
    }

    testWidgets('lost on the way, the next press posts it', (t) async {
      await _open(t, store, _invoice(33, [_hotel('Makkah')]));
      await enter(t, line: false);
      store.wire.addAll(lineDown);
      await _say(t);
      expect(_refs(store), isEmpty);
      expect(await _say(t), startsWith('Post this cost?'));
      expect(_refs(store), ['COST-1']);
      closed(t, posted);
    });

    testWidgets('the figure is changed before the list shows it: the cost '
        'that went through is corrected, not joined', (t) async {
      await _open(t, store, _invoice(34, [_hotel('Makkah')]), behind: true);
      await enter(t, line: false);
      store.wire.addAll(noAnswer);
      await _say(t);
      await _type(t, '260000');
      await _catchUp(t, store);
      expect(_box(t), '260000', reason: 'nobody is interrupted');
      expect(
          await _say(t),
          allOf(startsWith('Change this cost?'),
              contains('COST-1 (PKR 240,000) is cancelled')));
      expect(_standing(store), ['COST-2 260000']);
    });

    testWidgets('it is put on its line before the list shows it: one bill, '
        'on the line', (t) async {
      await _open(t, store, _invoice(35, [_hotel('Makkah')]), behind: true);
      await enter(t, line: false);
      store.wire.addAll(noAnswer);
      await _say(t);
      await _press(t, 'cost-line-0');
      expect(_box(t), '240000');
      await _catchUp(t, store);
      expect(await _say(t), startsWith('Change this cost?'));
      expect(_onLines(store), ['COST-2 240000 line 1']);
    });

    testWidgets('it arrives after the window gave up on it: never beside the '
        'one of the next press', (t) async {
      await _open(t, store, _invoice(36, [_hotel('Makkah')]));
      await enter(t, line: false);
      store.wire.add(Wire.slow);
      await _say(t);
      expect(_refs(store), isEmpty);
      await _type(t, '260000');
      await _say(t);
      expect(_standing(store), ['COST-1 260000']);
      await _arrive(t, store);
      expect(_refs(store), ['COST-1']);
      expect(_standing(store), ['COST-1 260000']);
    });

    // The window is closed on the error, opened again, and the same cost is
    // typed a second time.
    testWidgets('it is entered again in a new window: said to be there, not '
        'posted beside itself', (t) async {
      await _open(t, store, _invoice(40, [_hotel('Makkah')]), behind: true);
      await enter(t, line: false);
      store.wire.addAll(noAnswer);
      await _say(t);
      await _openAgain(t);
      await enter(t, line: false);
      // The list behind the new window still lags; the entries are read
      // from the database after the question, and the cost sent before is
      // found there.
      await _say(t);
      expect(
          _text(t, 'cost-error'),
          allOf(
              contains('COST-1, sent before without an answer, is in the '
                  'ledger: PKR 240,000 to ${_desk.name}.'),
              contains('Nothing was posted now.')));
      expect(_refs(store), ['COST-1']);
      await _catchUp(t, store);
      expect(_refs(store), ['COST-1']);
    });

    testWidgets('the window is closed while the answer is awaited, and the '
        'cost entered again', (t) async {
      await _open(t, store, _invoice(48, [_hotel('Makkah')]));
      await enter(t, line: false);
      store
        ..gate = Completer()
        ..wire.addAll(noAnswer);
      await _say(t);
      expect(find.text('Posting…'), findsOneWidget);
      await _openAgain(t);
      store.gate!.complete();
      await _settle(t);
      expect(_refs(store), ['COST-1']);
      await enter(t, line: false);
      expect(await _say(t), '');
      expect(_text(t, 'cost-error'), contains('COST-1, sent before'));
      expect(_refs(store), ['COST-1']);
    });

    testWidgets('left for another line, it is said once that it went through '
        'before the other cost is posted', (t) async {
      await _open(
          t, store, _invoice(49, [_hotel('Makkah'), _hotel('Madinah')]),
          behind: true);
      await enter(t, line: true);
      store.wire.addAll(noAnswer);
      await _say(t);
      await _press(t, 'cost-line-1');
      await _type(t, '90000');
      await _catchUp(t, store);
      expect(await _say(t), '');
      expect(_text(t, 'cost-error'), contains('COST-1, sent before'));
      expect(await _say(t), startsWith('Post this cost?'));
      expect(_onLines(store), ['COST-1 240000 line 1', 'COST-2 90000 line 2']);
    });

    testWidgets('left for a cost not listed above: both costs stand, none '
        'takes the place of the other', (t) async {
      await _open(
          t, store, _invoice(50, [_hotel('Makkah'), _hotel('Madinah')]),
          behind: true);
      await enter(t, line: true);
      store.wire.addAll(noAnswer);
      await _say(t);
      await _press(t, 'cost-other');
      await _type(t, '5000');
      await _catchUp(t, store);
      expect(await _say(t), '');
      expect(_text(t, 'cost-error'), contains('COST-1, sent before'));
      expect(await _say(t), startsWith('Post this cost?'));
      expect(_onLines(store), ['COST-1 240000 line 1', 'COST-2 5000 no line']);
    });

    testWidgets('it arrives while the new window is filled in: said once, and '
        'another cost can still be posted', (t) async {
      await _open(t, store, _invoice(47, [_hotel('Makkah')]));
      await enter(t, line: false);
      store.wire.add(Wire.slow);
      await _say(t);
      await _openAgain(t);
      await enter(t, line: false, amount: '5000');
      await _arrive(t, store);
      expect(await _say(t), '');
      expect(_text(t, 'cost-error'), contains('COST-1, sent before'));
      expect(_standing(store), ['COST-1 240000']);
      // The vendor has a cost on no service of this invoice already: the
      // question names it.
      expect(await _say(t), startsWith('Post one more cost to this vendor?'));
      expect(_standing(store), ['COST-1 240000', 'COST-2 5000']);
    });

    testWidgets('a second cost just like the first is not taken for it while '
        'the list is behind', (t) async {
      await _open(t, store, _invoice(37, [_hotel('Makkah')]), behind: true);
      await enter(t, line: false, amount: '5000');
      await _say(t);
      expect(_standing(store), ['COST-1 5000']);
      await enter(t, line: false, amount: '5000');
      await _say(t);
      expect(
          _text(t, 'cost-error'),
          allOf(contains('COST-1), posted for the whole invoice'),
              contains('Nothing was posted now.')));
      await _catchUp(t, store);
      await _say(t);
      expect(_standing(store), ['COST-1 5000', 'COST-2 5000']);
    });
  });

  // The old bill out and the new one in: both, or neither.
  group('a correction is one step in the ledger', () {
    for (final (place, line) in places) {
      for (final behind in [false, true]) {
        testWidgets(
            'on $place: lost on the way it has changed nothing, and the next '
            'press makes it${behind ? ', before the list has caught up' : ''}',
            (t) async {
          await correct(t, 41, line: line, behind: behind);
          store.wire.addAll(lineDown);
          await _say(t);
          expect(_refs(store), ['COST-1']);
          expect(_box(t), '250000');
          expect(await _say(t), startsWith('Change this cost?'));
          expect(_refs(store), ['COST-1', 'COST-1-REV', 'COST-2']);
          expect(_standing(store), ['COST-2 250000']);
          closed(t, 'Cost changed.');
        });
      }

      testWidgets('on $place: only its answer was lost, and the next press '
          'finds it and posts nothing more', (t) async {
        await correct(t, 42, line: line, behind: true);
        store.wire.addAll(noAnswer);
        await _say(t);
        expect(_standing(store), ['COST-2 250000']);
        expect(_text(t, 'cost-error'), contains('may have gone through'));
        await _say(t);
        expect(_refs(store), ['COST-1', 'COST-1-REV', 'COST-2']);
        expect(_standing(store), ['COST-2 250000']);
        closed(t, 'Cost changed.');
      });

      testWidgets('on $place: only its answer was lost, the list shows it, '
          'and the form closes by itself', (t) async {
        await correct(t, 46, line: line);
        store.wire.addAll(noAnswer);
        await _say(t);
        expect(_refs(store), ['COST-1', 'COST-1-REV', 'COST-2']);
        closed(t, 'Cost changed.');
      });

      testWidgets('on $place: changed once more after the lost answer, it is '
          'the bill that went through that is corrected', (t) async {
        await correct(t, 43, line: line, behind: true);
        store.wire.addAll(noAnswer);
        await _say(t);
        await _type(t, '260000');
        // The window has yet to learn that the first one is there.
        await _say(t);
        expect(_text(t, 'cost-error'), contains('already in the ledger'));
        expect(_standing(store), ['COST-2 250000']);
        await _catchUp(t, store);
        expect(await _say(t), contains('COST-2 (PKR 250,000) is cancelled'));
        expect(_standing(store), ['COST-3 260000']);
      });

      testWidgets('on $place: the Firestore client asks again by itself, and '
          'it is made at the first press', (t) async {
        await correct(t, 44, line: line, behind: true);
        store.wire.addAll(askedAgain);
        await _say(t);
        expect(_refs(store), ['COST-1', 'COST-1-REV', 'COST-2']);
        expect(_standing(store), ['COST-2 250000']);
        closed(t, 'Cost changed.');
      });
    }

    // The server may not have told of a closed month: the reversal is dated
    // today and passed, the new bill never could.
    testWidgets('a new bill the ledger refuses leaves the old one standing',
        (t) async {
      await correct(t, 45);
      store.blocks = (path, data) => path.endsWith('COST-2');
      await _say(t);
      expect(_refs(store), ['COST-1']);
      expect(_standing(store), ['COST-1 240000']);
      expect(_text(t, 'cost-error'), startsWith('The ledger did not take this.'));
      store.blocks = null;
      await _say(t);
      expect(_standing(store), ['COST-2 250000']);
    });

    // Two people at one login, or one person at two screens.
    for (final (who, by) in [
      ('somebody else', 'other@example.test'),
      ('the same login on another screen', 'ceo@example.test'),
    ]) {
      testWidgets('taken back by $who meanwhile: nothing is posted on top',
          (t) async {
        await correct(t, 8);
        await _writer.post(
            buildCostReversal(_txns(store).single,
                by: by, approved: true, now: DateTime.now()),
            logAs: 'removed on another screen');
        await _settle(t);
        for (var press = 0; press < 2; press++) {
          await _say(t);
          expect(_text(t, 'cost-error'),
              contains('COST-1 was changed or cancelled meanwhile'));
          expect(_refs(store), ['COST-1', 'COST-1-REV']);
        }
      });
    }
  });

  // A cost entered on no line is opened again to be put where it belongs.
  // "Add cost" on the line dropped the bill that was open, and a second one
  // was posted beside it.
  group('a posted cost on no line, opened with Edit', () {
    Future<void> openFree(WidgetTester t, int n) async {
      await _open(
          t,
          store,
          _invoice(n, [_hotel('Makkah'), _hotel('Madinah'), _visa(3)],
              dept: 'umrah'));
      await _press(t, 'cost-other');
      await _vendor(t);
      await _type(t, '240000');
      await _say(t);
      expect(_onLines(store), ['COST-1 240000 no line']);
      await _press(t, 'cost-edit-${_number(n)}-COST-1');
    }

    testWidgets('and put on a hotel is taken back and posted there',
        (t) async {
      await openFree(t, 51);
      await _press(t, 'cost-line-0');
      expect(_box(t), '240000');
      expect(find.widgetWithText(FilledButton, 'Save change'), findsOneWidget);
      expect(
          await _say(t),
          allOf(startsWith('Change this cost?'),
              contains('COST-1 (PKR 240,000) is cancelled')));
      expect(_refs(store), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(_onLines(store), ['COST-2 240000 line 1']);
    });

    testWidgets('first on the wrong hotel, with another figure, and with the '
        'answer lost: still one bill', (t) async {
      await openFree(t, 52);
      await _type(t, '250000');
      await _press(t, 'cost-line-0');
      store.wire.addAll(noAnswer);
      _behind = true;
      await _say(t);
      expect(_onLines(store), ['COST-2 250000 line 1']);
      await _press(t, 'cost-line-1');
      await _type(t, '250000');
      await _catchUp(t, store);
      expect(await _say(t), contains('COST-2 (PKR 250,000) is cancelled'));
      expect(_onLines(store), ['COST-3 250000 line 2']);
    });

    testWidgets('a line of another service takes a cost of its own, unless '
        'the service of the open one is set to it', (t) async {
      await openFree(t, 53);
      await _press(t, 'cost-line-2');
      await _type(t, '30000');
      // The same vendor has the 240,000 on no service of this invoice.
      expect(await _say(t), startsWith('Post one more cost to this vendor?'));
      expect(_onLines(store), ['COST-1 240000 no line', 'COST-2 90000 line 3']);

      store.clear();
      await openFree(t, 55);
      await _press(t, 'cost-service');
      await t.tap(find.text('Visa').last);
      await _settle(t);
      await _press(t, 'cost-line-2');
      expect(_box(t), '', reason: 'a hotel\'s sum is no visa\'s');
      await _type(t, '30000');
      expect(await _say(t), startsWith('Change this cost?'));
      expect(_onLines(store), ['COST-2 90000 line 3']);
    });

    testWidgets('the hotel got its cost meanwhile: nothing is changed',
        (t) async {
      await openFree(t, 54);
      await _press(t, 'cost-line-0');
      await _writer.post(
          buildCostBill(
              invoice: _invoice(54, [_hotel('Makkah')]),
              n: 2,
              vendorId: _desk.id,
              vendorName: _desk.name,
              service: 'hotels',
              amountPkr: 200000,
              by: 'other@example.test',
              approved: true,
              now: DateTime.now(),
              note: costLineTag(0, 'Hotel')),
          logAs: 'entered on another screen');
      await _settle(t);
      await _press(t, 'cost-post');
      expect(_text(t, 'cost-error'), startsWith('Costing already added'));
      expect(_onLines(store), ['COST-1 240000 no line', 'COST-2 200000 line 1']);
    });
  });

  // A clerk who keeps pressing, on a line where anything may happen. Every
  // seed is one cost: new, or posted already on a line or on no line. He
  // may change the figure and put a cost from no line on the hotel; the
  // list may lag; a write may get lost, lose its answer once or for good,
  // or arrive long after.
  testWidgets('whatever is lost and in whatever order, one cost is one bill',
      (t) async {
    _rounds = 1;
    addTearDown(() => _rounds = 4);
    for (var seed = 1; seed <= 30; seed++) {
      final r = Random(seed);
      final log = <String>['seed $seed'];
      bool one(int of) => r.nextInt(of) == 0;
      store.clear();
      final d = _invoice(200 + seed, [_hotel('Makkah'), _hotel('Madinah')]);
      final begins = r.nextInt(3); // with none, with one on a line, on none
      var line = begins == 0 ? one(2) : begins == 1;
      var amount = 240000;
      if (begins > 0) {
        await _writer.post(
            buildCostBill(
                invoice: d,
                n: 1,
                vendorId: _desk.id,
                vendorName: _desk.name,
                service: 'hotels',
                amountPkr: 200000,
                by: _ceo.email,
                approved: true,
                now: DateTime.now(),
                note: line ? costLineTag(0, d.items.first.title) : ''),
            logAs: 'posted before');
      }
      await _open(t, store, d, behind: one(2));
      if (begins == 0) {
        await enter(t, line: line, amount: '$amount');
      } else {
        await _press(
            t, line ? 'cost-line-edit-0' : 'cost-edit-${d.number}-COST-1');
        await _type(t, '$amount');
      }
      log.add('begins $begins, line $line, behind $_behind');

      Future<void> press() async {
        await _say(t);
        log.add('${_standing(store)} ${_text(t, 'cost-error')}');
        final bills = _standing(store).length;
        expect(bills, lessThanOrEqualTo(1), reason: log.join('\n'));
        if (begins > 0) expect(bills, 1, reason: log.join('\n'));
      }

      for (var n = 0; n < 6; n++) {
        if (one(3)) await _arrive(t, store);
        if (one(3)) await _catchUp(t, store);
        if (!_has('cost-post')) break;
        if (one(3)) {
          await _type(t, '${amount += 1000}');
          log.add('typed $amount');
        }
        if (!line && one(3) && _has('cost-line-0')) {
          await _press(t, 'cost-line-0');
          await t.tap(find.text('Total'));
          await _type(t, '$amount');
          line = true;
          log.add('put on the line');
        }
        final (what, wire) = [
          ('clear', const <Wire>[]),
          ('down', lineDown),
          ('no answer', noAnswer),
          ('asked again', askedAgain),
          ('slow', const [Wire.slow]),
        ][r.nextInt(5)];
        log.add(what);
        store.wire.addAll(wire);
        await press();
        store.wire.clear();
      }
      // The line is good again and the list is up to date.
      await _arrive(t, store);
      await _catchUp(t, store);
      for (var n = 0; n < 2 && _has('cost-post'); n++) {
        await press();
      }
      await _arrive(t, store);
      expect(_has('cost-post'), isFalse, reason: log.join('\n'));
      final bill = standingCostBills(_txns(store))[d.number]!.single;
      expect([bill.amountPkr, costLineIndexOf(bill.description)],
          [amount, line ? 0 : null],
          reason: log.join('\n'));
    }
  });
  // The ledger takes nothing dated in a closed month and does not say why.
  group('a cost date in a closed month', () {
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month, 0);

    Future<void> dated(WidgetTester t, DateTime day) async {
      t
          .widget<EntryDateButton>(find.byKey(const ValueKey('cost-date')))
          .onPicked(day);
      await _settle(t);
    }

    testWidgets('a correction is refused before anything is written',
        (t) async {
      final d = _invoice(5, [_hotel('Makkah')]);
      await _open(t, store, d);
      await _enterTotal(t, '240000');
      await _say(t);
      await _open(t, store, d,
          books: () async => Books(closedThrough: monthKey(lastMonth)));
      await _press(t, 'cost-line-edit-0');
      await _type(t, '250000');
      await dated(t, lastMonth);
      await _press(t, 'cost-post');
      expect(find.text('Change this cost?'), findsNothing);
      expect(
          _text(t, 'cost-error'),
          startsWith('${monthName(monthKey(lastMonth))} is closed, so no cost '
              'can be dated in it. Nothing was changed.'));
      expect(_refs(store), ['COST-1']);

      // A day of the month that is running goes through.
      await dated(t, now);
      await _say(t);
      expect(_standing(store), ['COST-2 250000']);
    });

    testWidgets('the same cost on all is refused too', (t) async {
      final d = _invoice(6, [_visa(1), _visa(1)], dept: 'visas');
      await _open(t, store, d,
          books: () async => Books(closedThrough: monthKey(lastMonth)));
      await _press(t, 'cost-line-0');
      await _vendor(t);
      await _type(t, '30000');
      await dated(t, lastMonth);
      await _press(t, 'cost-post-all');
      expect(_text(t, 'cost-error'), contains('is closed'));
      expect(_refs(store), isEmpty);
    });

    testWidgets('an earlier month that is open, or a server that does not '
        'answer, stops nothing; for today the server is not asked', (t) async {
      var asked = 0;
      final d = _invoice(7, [_hotel('Makkah'), _hotel('Madinah')]);
      await _open(t, store, d, books: () async {
        if (++asked == 1) return const Books();
        throw const SafeguardRefused('The server could not be reached.');
      });
      await _enterTotal(t, '240000');
      await _say(t);
      expect(asked, 0);
      await _enterTotal(t, '90000', line: 1);
      await dated(t, lastMonth);
      await _say(t);
      expect(asked, 1);
      await _press(t, 'cost-line-edit-1');
      await _type(t, '95000');
      await _say(t);
      expect(asked, 2);
      expect(_standing(store), ['COST-1 240000', 'COST-3 95000']);
    });
  });

  // The box took digits and commas only: the point was dropped, so SAR
  // 5,844.16 became 584,416 (PKR 45,000,032 at 77), and no amount with
  // halalas could be entered here at all.
  testWidgets('SAR 5,844.16 is typed and posted as SAR 5,844.16', (t) async {
    final d = _invoice(11, [_hotel('Makkah')]);
    await _open(t, store, d);
    await _enterTotal(t, '5844.16');
    await _currency(t, 'SAR', '77');
    expect(_box(t), '5844.16');
    expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('cost-amount')))
            .keyboardType,
        const TextInputType.numberWithOptions(decimal: true));
    expect(_text(t, 'cost-preview'),
        contains('Posts PKR 450,000.32 to the vendor.'));
    await _say(t);
    final bill = _txns(store).single;
    expect(bill.amountFx, 5844.16);
    expect(bill.amountPkr, 450000.32);

    // One key more on a figure that is already there keeps the point.
    await _press(t, 'cost-line-edit-0');
    await _type(t, '${_box(t)}0');
    expect(_box(t), '5844.160');
    expect(_text(t, 'cost-preview'),
        contains('Posts PKR 450,000.32 to the vendor.'));
  });

  // "Post the rest again; nothing is entered twice", says the window when
  // the connection is lost half-way. The open line was posted again.
  for (final (what, wire, behind) in [
    ('lost at the second line', lineDown, false),
    ('its answer lost at the second line', noAnswer, false),
    ('its answer lost there, the list behind', noAnswer, true),
  ]) {
    testWidgets('the same cost on all, $what, and pressed again: one bill '
        'for each line', (t) async {
      final d = _invoice(9, [_visa(1), _visa(1), _visa(1)], dept: 'visas');
      await _open(t, store, d, behind: behind);
      await _press(t, 'cost-line-0');
      await _vendor(t);
      await _type(t, '30000');
      store.wire.addAll([Wire.clear, ...wire]);
      await _say(t, key: 'cost-post-all');
      expect(_text(t, 'cost-error'), startsWith('1 of 3 were posted, then:'));
      expect(_text(t, 'cost-error'), contains('nothing is entered twice'));
      await _say(t, key: 'cost-post-all');
      expect(_onLines(store), [
        'COST-1 30000 line 1',
        'COST-2 30000 line 2',
        'COST-3 30000 line 3',
      ]);
      expect(_text(t, 'cost-error'), '');
    });
  }

  testWidgets('the same cost on the one line that is left: the button and '
      'the question speak of one', (t) async {
    await _open(t, store, _invoice(14, [_hotel('Makkah'), _hotel('Madinah')]));
    await _enterTotal(t, '90000');
    expect(find.text('Post same cost on all 2 uncosted'), findsOneWidget);
    store.wire.addAll([Wire.clear, ...lineDown]);
    await _say(t, key: 'cost-post-all');
    expect(
        find.text('Post same cost on the 1 uncosted line'), findsOneWidget);
    expect(
        await _say(t, key: 'cost-post-all'),
        allOf(
            startsWith('Post this cost on 1 service?'),
            contains('PKR 90,000 for the stay, PKR 90,000 in all, will be '
                'owed to ${_desk.name} for 1 Hotel line on invoice '
                '${_number(14)}. It gets its own entry in the vendor ledger, '
                'so it can be reversed without the others.'),
            endsWith('Post 1 cost')));
    expect(find.text('Cost posted on 1 service to ${_desk.name}.'),
        findsOneWidget);
    expect(_onLines(store), ['COST-1 90000 line 1', 'COST-2 90000 line 2']);
  });

  testWidgets('a cost sent on no line without an answer is not joined by the '
      'same cost on all lines', (t) async {
    await _open(t, store, _invoice(15, [_visa(1), _visa(1)], dept: 'visas'),
        behind: true);
    await _press(t, 'cost-other');
    await _vendor(t);
    await _type(t, '30000');
    store.wire.addAll(noAnswer);
    await _say(t);
    await _press(t, 'cost-line-0');
    await _catchUp(t, store);
    await _press(t, 'cost-post-all');
    expect(_text(t, 'cost-error'), contains('COST-1, sent before without'));
    expect(_onLines(store), ['COST-1 30000 no line']);
  });

  // One figure on several lines fits only lines worked out the same way.
  // A package's hotel part is per person, a hotel line by the night:
  // "PKR 50,000 per person" posted 200,000 on the one and 2,000,000 on
  // the other.
  group('"Post same cost on all" keeps to lines worked out the same way', () {
    const package = InvoiceItem(
        title: 'Umrah package · ZZ Economy · 10 nights',
        qty: 4,
        unitPkr: 200000,
        details: [
          ItemDetail('Package', 'ZZ Economy'),
          ItemDetail('Travellers', '4'),
        ]);
    final transfer = transportLine(
        route: 'Jeddah - Makkah', vehicle: 'HiAce', vehicles: 2, ratePkr: 1);

    String button() =>
        find
            .descendant(
                of: find.byKey(const ValueKey('cost-post-all')),
                matching: find.byType(Text))
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .firstOrNull ??
        'no button';

    testWidgets('a hotel line and the hotel part of a package', (t) async {
      final d = _invoice(21, [package, _hotel('Makkah'), _hotel('Madinah')],
          dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-0-hotels');
      expect(button(), 'no button');
      await _press(t, 'cost-line-1');
      expect(button(), 'Post same cost on all 2 uncosted');
      await _vendor(t);
      await _type(t, '1000');
      // The window opens in the basis the lines were sold in (per room
      // per night, since the hotel ways of 22 Dec): 2 rooms × 10 nights
      // on each line.
      expect(await _say(t, key: 'cost-post-all'),
          contains('PKR 1,000 per room per night, PKR 40,000 in all'));
      expect(_standing(store), ['COST-1 20000', 'COST-2 20000']);
    });

    testWidgets('a transfer and the transport part of a package', (t) async {
      final d = _invoice(22, [package, transfer], dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-0-transport');
      expect(button(), 'no button');
      await _press(t, 'cost-line-1');
      expect(button(), 'no button');
    });

    testWidgets('visas on their own lines and the visa part of a package are '
        'both per person', (t) async {
      final d = _invoice(23, [package, _visa(3)], dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-1');
      expect(button(), 'Post same cost on all 2 uncosted');
    });

    // Audit 29, costing-E5: the visa vendor was owed for a guide too.
    testWidgets('a guide or a service charge gets no visa cost', (t) async {
      final d = _invoice(24, [
        _visa(5),
        const InvoiceItem(title: 'Service: Guide - Makkah', unitPkr: 23000),
        const InvoiceItem(title: 'Service charges', unitPkr: 5000),
      ], dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-0');
      expect(button(), 'no button');
    });

    testWidgets('two visa lines still share one cost', (t) async {
      final d = _invoice(25, [
        _visa(5),
        const InvoiceItem(title: 'Service charges', unitPkr: 5000),
        _visa(2),
      ], dept: 'umrah');
      await _open(t, store, d);
      await _press(t, 'cost-line-0');
      expect(button(), 'Post same cost on all 2 uncosted');
    });
  });

  // SAR 32,000 at 76.3549 is PKR 2,443,356.80; the bill, the statement
  // and the PDF said "at 76.35 = PKR 2,443,356.80", which is not.
  group('the rate of exchange in the words of a bill', () {
    testWidgets('a hotel and a visa posted at 76.3549 say 76.3549',
        (t) async {
      final d = _invoice(12, [_hotel('Makkah'), _visa(4)], dept: 'umrah');
      await _open(t, store, d);
      await _enterTotal(t, '32000');
      await _currency(t, 'SAR', '76.3549');
      const hotel = 'Total for the stay: SAR 32,000 at 76.3549 = '
          'PKR 2,443,356.80 (10 nights × 2 rooms, 4 persons)';
      expect(_text(t, 'cost-preview'), startsWith(hotel));
      await _say(t);

      await _press(t, 'cost-line-1');
      await _type(t, '470');
      const visa = 'SAR 470 per person × 4 persons = SAR 1,880 at 76.3549 '
          '= PKR 143,547.21';
      expect(_text(t, 'cost-preview'), startsWith(visa));
      await _say(t);

      final bills = _txns(store)..sort((a, b) => a.refNo.compareTo(b.refNo));
      expect(costWorkingWords(bills.first), hotel);
      expect(bills.first.amountPkr, 2443356.8);
      expect(costWorkingWords(bills.last), visa);
      expect(costStatementDetails(bills.first, [d]).last, 'Cost: $hotel');
    });

    test('per vehicle, and an old bill that has no words of its own', () {
      expect(
          perVehicleCostWords(
              currency: 'SAR',
              perVehicleFx: 300,
              vehicles: 2,
              fxAmount: 600,
              fxRate: 76.355,
              amountPkr: 45813),
          'SAR 300 per vehicle × 2 vehicles = SAR 600 at 76.355 '
          '= PKR 45,813');
      final d = _invoice(13, [_visa(2)], dept: 'visas');
      final old = FinTxn(
          voucher: VoucherType.bill,
          date: DateTime(2026, 12, 1),
          debitAccountId: 'cos_visas',
          creditAccountId: kAccountsPayableId,
          amountPkr: 71773.61,
          partyId: _desk.id,
          refNo: '${d.number}-COST-1',
          description: 'Cost of invoice ${d.number} — Visa — ${_desk.name} — '
              'Line 1: ${d.items.single.title}',
          currency: 'SAR',
          amountFx: 940,
          fxRate: 76.3549);
      expect(
          costStatementDetails(old, [d]).last,
          'Cost: SAR 470 per person × 2 persons = SAR 940 at 76.3549 '
          '= PKR 71,773.61');
    });

    test('up to two decimals it reads as on every bill so far', () {
      String words(double rate) => perPersonCostWords(
          currency: 'SAR',
          perPersonFx: 1,
          persons: 1,
          fxAmount: 1,
          fxRate: rate,
          amountPkr: 1);
      for (final (rate, says) in [
        (77.0, '77'),
        (77.5, '77.50'),
        (76.35, '76.35'),
        (76.3549, '76.3549'),
        (0.012995, '0.012995'),
      ]) {
        expect(words(rate), contains('= SAR 1 at $says = PKR 1'));
      }
    });
  });
}
