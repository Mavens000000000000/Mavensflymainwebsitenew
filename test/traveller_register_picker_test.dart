// The Traveller Register opened to choose travellers (C4): searched on
// the server, paged, with each traveller's state, and a warning naming
// the agent and invoice of anyone another invoice holds.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/invoice_travellers.dart';
import 'package:mavensfly/features/admin/traveller_register.dart';

import 'traveller_register_fixtures.dart';

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

/// Opens the picker for a [serviceKey] invoice; answers what it gave.
Future<List<RegisterTraveller>?> Function() _open(
    WidgetTester t, FakeRegister reg,
    {String serviceKey = 'visa', String invoice = 'MF-INV-20261218-0001'}) {
  t.view.physicalSize = const Size(1400, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  List<RegisterTraveller>? got;
  var done = false;
  return () async {
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async {
                got = await showTravellerPicker(c,
                    pickFor: 'this invoice',
                    serviceKey: serviceKey,
                    invoice: invoice,
                    load: reg.call);
                done = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await _settle(t);
    return done ? got : null;
  };
}

String _text(WidgetTester t, Key key) =>
    (t.widget<Text>(find.byKey(key))).data ?? '';

void main() {
  testWidgets('a traveller another invoice holds for this service is named '
      'with its agent and invoice and cannot be ticked', (t) async {
    final reg = FakeRegister([kAli, kBilal]);
    await _open(t, reg)();
    expect(reg.loads, 1);
    expect(reg.queries.single.pick, isTrue);
    expect(
        _text(t, const ValueKey('register-warning-P:AB1000004')),
        startsWith('On MF-INV-20261210-0009 for Karwan Travels (Visa). '
            'Cannot be chosen for this visa'));
    final box = t.widget<Checkbox>(
        find.byKey(const ValueKey('register-tick-P:AB1000004')));
    expect(box.onChanged, isNull);
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000004')));
    await t.pump();
    expect(find.text('Tick travellers'), findsOneWidget);
    // The status of each person is shown beside them.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('register-status-P:AB1000004')),
            matching: find.text('Allocated to Invoice')),
        findsOneWidget);
    // A free traveller can be ticked and is handed back with records.
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    expect(t.takeException(), isNull);
  });

  /// Opens the picker with [extra] settings; answers what it gave.
  Future<List<RegisterTraveller>?> Function() openWith(WidgetTester t,
      FakeRegister reg,
      {String serviceKey = 'visa',
      String invoice = 'MF-INV-20261218-0001',
      bool mayAllowTwice = false,
      RegisterPage? initialPage,
      Size size = const Size(1400, 1100)}) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<RegisterTraveller>? got;
    return () async {
      await t.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () async => got = await showTravellerPicker(c,
                    pickFor: 'this invoice',
                    serviceKey: serviceKey,
                    invoice: invoice,
                    mayAllowTwice: mayAllowTwice,
                    initialPage: initialPage,
                    load: reg.call),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('open'));
      await _settle(t);
      return got;
    };
  }

  bool tickable(WidgetTester t, String key) =>
      t.widget<Checkbox>(find.byKey(ValueKey('register-tick-$key'))).onChanged !=
      null;

  // Bilal's visa sheet row is on another invoice; with a saved-list entry
  // too he has a record free to bill another service.
  final bilalWithList = RegisterTraveller(
    key: kBilal.key,
    name: kBilal.name,
    passportNumber: kBilal.passportNumber,
    status: kBilal.status,
    warning: kBilal.warning,
    records: [
      ...kBilal.records,
      const RegisterRecord(
          ref: 'list:l4',
          source: 'list',
          state: 'Unposted',
          listAccountId: 'AG7'),
    ],
  );

  testWidgets('C-R1: held for another service with a record free: a warning, '
      'and it can be ticked (D1)', (t) async {
    final reg = FakeRegister([kAli, bilalWithList]);
    final got = await openWith(t, reg, serviceKey: 'hotel')();
    expect(got, isNull);
    expect(_text(t, const ValueKey('register-warning-P:AB1000004')),
        'On MF-INV-20261210-0009 for Karwan Travels (Visa)');
    expect(tickable(t, 'P:AB1000004'), isTrue);
  });

  testWidgets('C-R1: the only record on another invoice: red, named, and it '
      'cannot be ticked for any service', (t) async {
    final reg = FakeRegister([kAli, kBilal]);
    await openWith(t, reg, serviceKey: 'hotel')();
    expect(
        _text(t, const ValueKey('register-warning-P:AB1000004')),
        'On MF-INV-20261210-0009 for Karwan Travels (Visa). Their only '
        'record is on that invoice, so it cannot be billed again here '
        'until it is cancelled or reversed.');
    expect(tickable(t, 'P:AB1000004'), isFalse);
    expect(kBilal.blockedFor('ticket', invoice: 'MF-INV-2')?.ref, 'row:r4');
  });

  testWidgets('C-R2 and R5: a booking tag that names no service holds none: '
      'ticked for a visa and for an "other" invoice alike', (t) async {
    const zara = RegisterTraveller(
      key: 'P:ZB1000001',
      name: 'Zara Bano',
      passportNumber: 'ZB1000001',
      status: 'Selected in Draft',
      warning: 'On booking MF-BKG-1 (Traveller list)',
      records: [
        RegisterRecord(
            ref: 'list:lz',
            source: 'list',
            service: 'Traveller list',
            serviceKey: '',
            state: 'Selected in Draft',
            booking: 'MF-BKG-1'),
      ],
    );
    expect(zara.blockedFor('visa', invoice: 'MF-INV-3'), isNull);
    expect(zara.blockedFor('other', invoice: 'MF-INV-3'), isNull);
    final reg = FakeRegister([zara]);
    await openWith(t, reg)();
    expect(tickable(t, 'P:ZB1000001'), isTrue);
    expect(_text(t, const ValueKey('register-warning-P:ZB1000001')),
        'On booking MF-BKG-1 (Traveller list)');
  });

  testWidgets('R6: anyone but Accounts cannot tick a person held for the '
      'same service', (t) async {
    await openWith(t, FakeRegister([bilalWithList]))();
    expect(tickable(t, 'P:AB1000004'), isFalse);
  });

  testWidgets('R6: Accounts may tick a person held for the same service who '
      'has a record free, told that the save asks for the reason', (t) async {
    await openWith(t, FakeRegister([bilalWithList]), mayAllowTwice: true)();
    expect(tickable(t, 'P:AB1000004'), isTrue);
    expect(
        _text(t, const ValueKey('register-warning-P:AB1000004')),
        'On MF-INV-20261210-0009 for Karwan Travels (Visa). Accounts can '
        'allow a second invoice for this visa when saving, with the reason.');
  });

  testWidgets('R6: with no record free, not even Accounts', (t) async {
    await openWith(t, FakeRegister([kBilal]), mayAllowTwice: true)();
    expect(tickable(t, 'P:AB1000004'), isFalse);
  });

  testWidgets('C-E5: the page last seen paints at once, and the live one '
      'replaces it in the same open', (t) async {
    final stale = RegisterPage(travellers: const [kSara], total: 1);
    final live = RegisterTraveller(
      key: kSara.key,
      name: kSara.name,
      passportNumber: kSara.passportNumber,
      status: 'Allocated to Invoice',
      warning: 'On MF-INV-20261219-0002 for Karwan Travels (Visa)',
      records: const [
        RegisterRecord(
            ref: 'row:r2',
            source: 'sheet',
            service: 'Visa',
            serviceKey: 'visa',
            state: 'Allocated to Invoice',
            invoice: 'MF-INV-20261219-0002',
            partyName: 'Karwan Travels',
            partyType: 'agent'),
      ],
    );
    final reg = FakeRegister([live]);
    await openWith(t, reg, initialPage: stale)();
    expect(reg.loads, 1, reason: 'one live request behind the first paint');
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('register-status-P:AB1000002')),
            matching: find.text('Allocated to Invoice')),
        findsOneWidget);
    expect(tickable(t, 'P:AB1000002'), isFalse);
  });

  testWidgets('C-E7: on a phone (390 x 844) the name, the place and the '
      'warning keep the width; the filters fold away', (t) async {
    final reg = FakeRegister([kAli, kSara, kBilal, kHina, kOmar]);
    await openWith(t, reg, size: const Size(390, 844))();
    expect(t.takeException(), isNull);
    final title = t.getRect(find.text('Ali Raza  ·  AB1000001'));
    expect(title.width, greaterThan(200));
    expect(title.height, lessThan(30), reason: 'one line, not a letter a line');
    final warn = t.getRect(find.byKey(const ValueKey('register-warning-P:AB1000004')));
    expect(warn.width, greaterThan(200));
    expect(warn.height, lessThan(120));
    expect(find.byKey(const ValueKey('register-filter-Status')), findsNothing);
    final list = t.getRect(find.byType(ListView).last);
    // The list keeps most of the height (231 px before the filters
    // folded away).
    expect(list.height, greaterThan(300));
    await t.tap(find.byKey(const ValueKey('register-filters')));
    await t.pump();
    expect(find.byKey(const ValueKey('register-filter-Status')), findsOneWidget);
  });

  testWidgets('the search goes to the server: by passport, after a pause',
      (t) async {
    final reg = FakeRegister([kAli, kSara, kBilal, kOmar]);
    await _open(t, reg)();
    expect(_text(t, const ValueKey('register-count')),
        '4 of 4 travellers · 0 chosen');
    await t.enterText(
        find.byKey(const ValueKey('register-search')), 'AB1000002');
    await t.pump(const Duration(milliseconds: 100));
    expect(reg.loads, 1, reason: 'not on every keystroke');
    await _settle(t);
    expect(reg.loads, 2);
    expect(reg.queries.last.q, 'AB1000002');
    expect(reg.queries.last.pick, isTrue);
    expect(find.byKey(const ValueKey('register-row-P:AB1000002')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('register-row-P:AB1000001')),
        findsNothing);
    // The import reference and the agent's code find them too.
    await t.enterText(
        find.byKey(const ValueKey('register-search')), 'AG-0007');
    await _settle(t);
    expect(reg.queries.last.q, 'AG-0007');
    expect(find.byKey(const ValueKey('register-row-P:AB1000004')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('register-row-P:AB1000002')),
        findsNothing);
  });

  testWidgets('Load more adds the next page under the first', (t) async {
    final reg = FakeRegister([kAli, kBilal, kOmar, kSara], pageSize: 2);
    await _open(t, reg)();
    expect(find.byKey(const ValueKey('register-row-P:AB1000001')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('register-row-P:AB1000002')),
        findsNothing);
    expect(_text(t, const ValueKey('register-count')),
        '2 of 4 travellers · 0 chosen');
    await t.tap(find.byKey(const ValueKey('register-load-more')));
    await _settle(t);
    expect(reg.queries.last.after, isNotEmpty);
    expect(_text(t, const ValueKey('register-count')),
        '4 of 4 travellers · 0 chosen');
    expect(find.byKey(const ValueKey('register-row-P:AB1000001')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('register-row-P:AB1000002')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('register-load-more')), findsNothing);
  });

  testWidgets('browsing: a posted traveller shows the agent, invoice, '
      'posting date and reference; the filter offers the seven words',
      (t) async {
    final reg = FakeRegister([kHina, kAli]);
    t.view.physicalSize = const Size(1400, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [travellerRegisterLoaderProvider.overrideWithValue(reg.call)],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => showDialog<void>(
                  context: c, builder: (_) => const TravellerRegisterDialog()),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await _settle(t);
    expect(reg.queries.single.pick, isFalse);
    expect(_text(t, const ValueKey('register-where-P:AB1000005')),
        'Al Noor Travels (AG-0001) · MF-INV-20261212-0004 · '
        'Posted 12 Dec 2026 · Ref MF-PST-20261212-0001');
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('register-status-P:AB1000005')),
            matching: find.text('Posted to Agent')),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('register-filter-Status')));
    await t.pumpAndSettle();
    for (final w in kTravellerStates) {
      expect(find.text(w), findsWidgets, reason: w);
    }
    await t.tap(find.text('Posted to Agent').last);
    await _settle(t);
    expect(reg.queries.last.status, 'Posted to Agent');
    expect(find.byKey(const ValueKey('register-row-P:AB1000001')),
        findsNothing);
  });

  testWidgets('a booking\'s pick hands back a record (row:/list:), never '
      'the register key', (t) async {
    final reg = FakeRegister([kAli]);
    List<ListedTraveller>? got;
    t.view.physicalSize = const Size(1400, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [travellerRegisterLoaderProvider.overrideWithValue(reg.call)],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => got =
                  await showTravellerRegister(c, pickFor: 'this booking'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    expect(got!.single.id, 'row:r1');
    expect(got!.single.id, matches(RegExp(r'^(row|list):')));
  });

  testWidgets('R6: Accounts is asked why before a second invoice is allowed; '
      'the reason comes back to the save', (t) async {
    String? got = 'none';
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () async => got = await askAllowTwice(c,
                'Bilal Khan is already on MF-INV-20261210-0009 for Karwan '
                'Travels (Visa). Take them off this invoice; nothing was '
                'saved.'),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.textContaining('MF-INV-20261210-0009 for Karwan Travels'),
        findsOneWidget);
    FilledButton save() =>
        t.widget<FilledButton>(find.byKey(const ValueKey('allow-twice-save')));
    expect(save().onPressed, isNull, reason: 'no reason written yet');
    await t.enterText(
        find.byKey(const ValueKey('allow-twice-reason')), 'ok');
    await t.pump();
    expect(save().onPressed, isNull, reason: 'at least 4 letters');
    await t.enterText(find.byKey(const ValueKey('allow-twice-reason')),
        'Second Umrah visa, agent confirmed');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('allow-twice-save')));
    await t.pumpAndSettle();
    expect(got, 'Second Umrah visa, agent confirmed');
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Not now'));
    await t.pumpAndSettle();
    expect(got, isNull);
  });
}
