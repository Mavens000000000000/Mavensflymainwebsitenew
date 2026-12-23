// Travellers chosen once for an invoice and kept for every line (C3, C5,
// C6): the register is asked once per editor; Add line asks nothing and
// bills everyone chosen; a line can be narrowed or given another
// traveller; the service forms start with the invoice's travellers.
// The reader's PROBE 1 (one traveller on two lines took 3 picks and 3
// register loads) inverted.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/invoice_travellers.dart';

import 'traveller_register_fixtures.dart';

const _sales = StaffMember(
  email: 'sales.invoicer@example.test',
  name: 'Sana Khalid',
  department: Department.sales,
  enabled: true,
  perms: {'invoices.view': true, 'invoices.create': true, 'invoices.edit': true},
  permsConfigured: true,
);

Future<void> _open(WidgetTester t, FakeRegister reg,
    {List<InvoiceItem>? prefillItems,
    String dept = 'visas',
    InvoiceDoc? existing,
    TravellerListApi? api,
    StaffMember me = _sales}) async {
  t.view.physicalSize = const Size(1280, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(me)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    travellerRegisterLoaderProvider.overrideWithValue(reg.call),
    if (api != null) travellerListApiProvider.overrideWithValue(api),
  ]);
  addTearDown(container.dispose);
  container.listen(staffSelfProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showInvoiceEditor(context, container,
                existing: existing,
                prefillDept: dept,
                prefillName: 'Al Noor Travels',
                prefillItems: prefillItems),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.tap(find.text('open'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<void> _tapKey(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f.first);
  await t.tap(f.first);
  await _settle(t);
}

/// Ticks [keys] in the open register and uses them. When the editor
/// then offers a priced line for each traveller, [lines] says whether to
/// add them (true) or not (false); null when no offer is expected.
Future<void> _pick(WidgetTester t, List<String> keys, {bool? lines}) async {
  expect(find.byKey(const ValueKey('traveller-register')), findsOneWidget);
  for (final k in keys) {
    await t.ensureVisible(find.byKey(ValueKey('register-row-$k')));
    await t.tap(find.byKey(ValueKey('register-row-$k')));
    await t.pump();
  }
  await t.tap(find.byKey(const ValueKey('register-use')));
  await _settle(t);
  final offer = find.byKey(const ValueKey('traveller-line-add'));
  if (lines == null) {
    expect(offer, findsNothing, reason: 'no lines offered');
    return;
  }
  expect(offer, findsOneWidget, reason: 'one priced line each is offered');
  await t.tap(lines ? offer : find.text('Cancel').last);
  await _settle(t);
}

/// What line [i]'s traveller button says.
String _chip(WidgetTester t, int i) => t
    .widgetList<Text>(find.descendant(
        of: find.byKey(ValueKey('line-travellers-$i')),
        matching: find.byType(Text)))
    .first
    .data!;

int _lines(WidgetTester t) => find
    .byWidgetPredicate((w) =>
        w is TextField &&
        RegExp(r'^Item \d+ description$')
            .hasMatch(w.decoration?.labelText ?? ''))
    .evaluate()
    .length;

Future<void> _addLine(WidgetTester t) async {
  await t.ensureVisible(find.text('Add line'));
  await t.tap(find.text('Add line'));
  await _settle(t);
}

Future<void> _menu(WidgetTester t, int line, String item) async {
  await t.ensureVisible(find.byKey(ValueKey('line-travellers-$line')));
  await t.tap(find.byKey(ValueKey('line-travellers-$line')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(ValueKey(item)).last);
  await _settle(t);
}

String _snack(WidgetTester t) => t
    .widgetList<Text>(find.descendant(
        of: find.byType(SnackBar), matching: find.byType(Text)))
    .map((x) => x.data)
    .join(' | ');

String _words(WidgetTester t, int i) => t
    .widget<TextField>(find
        .byWidgetPredicate((w) =>
            w is TextField &&
            (w.decoration?.labelText ?? '') == 'Item ${i + 1} description')
        .first)
    .controller!
    .text;

RegisterTraveller _free(int n) => RegisterTraveller(
      key: 'P:ZZ${1000000 + n}',
      name: 'Pilgrim $n',
      passportNumber: 'ZZ${1000000 + n}',
      status: 'Unposted',
      records: [
        RegisterRecord(
            ref: 'list:p$n', source: 'list', state: 'Unposted'),
      ],
    );

/// A traveller list API that saves into [reg] as the server would: the
/// entry is under the account it was saved in.
class _Api implements TravellerListApi {
  _Api(this.reg);
  final FakeRegister reg;
  @override
  Future<List<TravellerAccount>> accounts() async => const [
        TravellerAccount(id: 'AG1', name: 'Al Noor Travels', type: 'agent'),
      ];
  @override
  Future<({int added, int skipped})> importRows(String accountId,
      {required String source, required List<TravellerDraft> rows}) async {
    for (final r in rows) {
      reg.all.add(RegisterTraveller(
        key: 'L:new1',
        name: r.name,
        status: 'Unposted',
        records: [
          RegisterRecord(
              ref: 'list:new1',
              source: 'list',
              listAccountId: accountId,
              state: 'Unposted'),
        ],
      ));
    }
    return (added: rows.length, skipped: 0);
  }

  @override
  Future<List<ListedTraveller>> travellers(String accountId) async => const [];
  @override
  Future<String> post(List<String> ids,
          {required String booking,
          String componentId = '',
          String service = ''}) async =>
      '';
  @override
  Future<({int removed, int kept})> remove(List<String> ids) async =>
      (removed: 0, kept: 0);
}

void main() {
  testWidgets('C-E2: two travellers from the visa sheet, chosen once: one '
      'register load, one priced line each (the sheet\'s amount); Add line '
      'three times asks nothing and bills "All 2 travellers"', (t) async {
    final reg = FakeRegister([kAli, kSara, kBilal, kOmar]);
    await _open(t, reg);
    expect(reg.loads, 0, reason: 'nothing is loaded until asked');
    await _tapKey(t, 'invoice-choose-travellers');
    // The held traveller is named with agent and invoice, not tickable.
    expect(
        t.widget<Checkbox>(
            find.byKey(const ValueKey('register-tick-P:AB1000004'))).onChanged,
        isNull);
    expect(find.textContaining('On MF-INV-20261210-0009 for Karwan Travels'),
        findsOneWidget);
    for (final k in ['P:AB1000001', 'P:AB1000002']) {
      await t.tap(find.byKey(ValueKey('register-row-$k')));
      await t.pump();
    }
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    // The console's own step: the rate asked once, the sheet's offered.
    expect(
        t.widget<TextField>(find.byKey(const ValueKey('traveller-line-rate')))
            .controller!
            .text,
        '45000');
    await t.tap(find.byKey(const ValueKey('traveller-line-add')));
    await _settle(t);
    expect(reg.loads, 1);
    expect(reg.queries.single.pick, isTrue);
    expect(_lines(t), 2, reason: 'the empty first line gave way');
    expect(_words(t, 0), 'Visa · Ali Raza · Passport AB1000001');
    expect(_words(t, 1), 'Visa · Sara Raza · Passport AB1000002');
    expect(_chip(t, 0), 'Ali Raza');
    expect(_chip(t, 1), 'Sara Raza');
    final prices = [
      for (final e in find
          .byWidgetPredicate(
              (w) => w is TextField && (w.controller?.text ?? '') == '45000')
          .evaluate())
        e,
    ];
    expect(prices.length, 2, reason: 'each line priced from the sheet');
    expect(_snack(t), contains('2 lines added, one for each.'));
    for (var n = 0; n < 3; n++) {
      await _addLine(t);
    }
    expect(_lines(t), 5);
    expect(reg.loads, 1, reason: 'Add line never asks again');
    for (var i = 2; i < 5; i++) {
      expect(_chip(t, i), 'All 2 travellers', reason: 'line ${i + 1}');
    }
    expect(find.byKey(const ValueKey('invoice-traveller-P:AB1000001')),
        findsOneWidget);
  });

  testWidgets('C-E1: a line narrowed to one traveller, and another traveller '
      'for one line only: later lines do not bill them', (t) async {
    final reg = FakeRegister([kAli, kSara, kOmar]);
    await _open(t, reg);
    await _tapKey(t, 'invoice-choose-travellers');
    await _pick(t, ['P:AB1000001', 'P:AB1000002'], lines: false);
    expect(_chip(t, 0), 'All 2 travellers');
    await _addLine(t);
    await _addLine(t);
    // Line 2 bills Ali only.
    await _menu(t, 1, 'line-traveller-P:AB1000002');
    expect(_chip(t, 1), 'Ali Raza');
    expect(_chip(t, 0), 'All 2 travellers');
    // Line 3 gets Omar too, for that line only.
    await _menu(t, 2, 'line-traveller-another');
    await _pick(t, ['L:l9']);
    expect(reg.loads, 2, reason: 'each open shows the live register');
    expect(_chip(t, 2), 'All 2 travellers + Omar Farooq');
    expect(_chip(t, 0), 'All 2 travellers');
    expect(_chip(t, 1), 'Ali Raza');
    expect(find.text('Omar Farooq (one line)'), findsOneWidget);
    // Two more lines: the invoice's own two, not Omar.
    await _addLine(t);
    await _addLine(t);
    expect(_chip(t, 3), 'All 2 travellers');
    expect(_chip(t, 4), 'All 2 travellers');
    // Everyone back on line 2.
    await _menu(t, 1, 'line-travellers-all');
    expect(_chip(t, 1), 'All 2 travellers');
  });

  testWidgets('C-E4: a line of six narrowed to one person in one tap',
      (t) async {
    final six = [for (var n = 1; n <= 6; n++) _free(n)];
    final reg = FakeRegister(six);
    await _open(t, reg, dept: 'transport');
    await _tapKey(t, 'invoice-choose-travellers');
    // Saved-list people, and the invoice has no transport line yet: the
    // lines are offered; not taken here.
    await _pick(t, [for (final p in six) p.key], lines: false);
    expect(_chip(t, 0), 'All 6 travellers');
    await t.ensureVisible(find.byKey(const ValueKey('line-travellers-0')));
    await t.tap(find.byKey(const ValueKey('line-travellers-0')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('line-traveller-only-P:ZZ1000003')));
    await _settle(t);
    expect(_chip(t, 0), 'Pilgrim 3');
  });

  testWidgets('C-E3: a saved invoice reopened: the travellers chosen go on '
      'the saved lines that name them, and the words say so', (t) async {
    final reg = FakeRegister([kAli, kSara]);
    const doc = InvoiceDoc(
      id: 'inv-old',
      number: 'MF-INV-20261201-0005',
      customerName: 'Al Noor Travels',
      phone: '+92 300 0000000',
      partyType: 'b2b',
      dept: 'visas',
      items: [
        InvoiceItem(
            title: 'Visa · Ali Raza · Passport AB1000001', unitPkr: 45000),
        InvoiceItem(
            title: 'Visa · Sara Raza · Passport AB1000002', unitPkr: 45000),
        InvoiceItem(title: 'Ziyarat tour', unitPkr: 12000),
      ],
    );
    await _open(t, reg, existing: doc);
    await _tapKey(t, 'invoice-choose-travellers');
    // Both are on lines already: no new line is offered for them.
    await _pick(t, ['P:AB1000001', 'P:AB1000002']);
    expect(_chip(t, 0), 'Ali Raza');
    expect(_chip(t, 1), 'Sara Raza');
    expect(_chip(t, 2), 'No traveller');
    final said = _snack(t);
    expect(said, contains('2 saved lines that name them now bill them.'));
    expect(said, contains('The other 1 saved line keeps who it bills.'));
    expect(said, isNot(contains('Every line bills them')));
  });

  testWidgets('C-E6: "Add manually" with no passport takes the person just '
      'saved, never a namesake under another account', (t) async {
    final reg = FakeRegister([kOmar]);
    await _open(t, reg, api: _Api(reg));
    await _tapKey(t, 'invoice-type-travellers');
    await t.enterText(
        find.byKey(const ValueKey('new-traveller-name')), 'Omar Farooq');
    await t.tap(find.byKey(const ValueKey('new-traveller-save')));
    await _settle(t);
    await _settle(t);
    // The console's own step for a typed traveller: one line each is
    // offered (not taken here).
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    // Saved under Al Noor (the invoice's agent), not Cash sale's Omar.
    expect(find.byKey(const ValueKey('invoice-traveller-L:new1')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-traveller-L:l9')), findsNothing);
  });

  testWidgets('C-E9: "Another traveller…" on a hotel line is judged for a '
      'hotel, the invoice\'s own choice for its visa', (t) async {
    final bilal = RegisterTraveller(
      key: kBilal.key,
      name: kBilal.name,
      passportNumber: kBilal.passportNumber,
      status: kBilal.status,
      warning: kBilal.warning,
      records: [
        ...kBilal.records,
        const RegisterRecord(
            ref: 'list:l4', source: 'list', state: 'Unposted'),
      ],
    );
    final reg = FakeRegister([kAli, bilal]);
    await _open(t, reg);
    await _tapKey(t, 'invoice-choose-travellers');
    bool tickable() => t
            .widget<Checkbox>(
                find.byKey(const ValueKey('register-tick-P:AB1000004')))
            .onChanged !=
        null;
    expect(tickable(), isFalse, reason: 'held for a visa: not on this visa');
    await _pick(t, ['P:AB1000001'], lines: false);
    await t.enterText(
        find
            .byWidgetPredicate((w) =>
                w is TextField &&
                (w.decoration?.labelText ?? '') == 'Item 1 description')
            .first,
        'Hotel · Makkah · 4 nights');
    await _settle(t);
    await _menu(t, 0, 'line-traveller-another');
    expect(tickable(), isTrue, reason: 'a hotel line: another service (D1)');
  });

  testWidgets('the service forms start with the invoice\'s travellers: the '
      'same person on a visa and a hotel, but not on two visa lines',
      (t) async {
    final reg = FakeRegister([kAli, kSara]);
    await _open(t, reg);
    await _tapKey(t, 'invoice-choose-travellers');
    await _pick(t, ['P:AB1000001', 'P:AB1000002'], lines: false);
    String names() => t
        .widget<TextField>(find.byKey(const ValueKey('svc-names')))
        .controller!
        .text;
    await _tapKey(t, 'invoice-add-visa');
    expect(names(), 'Ali Raza · AB1000001\nSara Raza · AB1000002');
    expect(
        t.widget<TextField>(find.byKey(const ValueKey('svc-travellers')))
            .controller!
            .text,
        '2');
    await t.enterText(find.byKey(const ValueKey('svc-visaType')), 'Umrah');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('svc-fee')),
            matching: find.byType(TextField)),
        '45000');
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await _settle(t);
    expect(_lines(t), 1, reason: 'the empty line gave way');
    expect(_chip(t, 0), 'All 2 travellers');
    // A hotel: both again (another service).
    await _tapKey(t, 'invoice-add-hotel');
    expect(names(), 'Ali Raza · AB1000001\nSara Raza · AB1000002');
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    // A second visa: nobody starts in it (both are on the visa line).
    await _tapKey(t, 'invoice-add-visa');
    expect(names(), '');
    await t.tap(find.text('Cancel').last);
    await _settle(t);
    expect(reg.loads, 1);
  });

  testWidgets('120 lines, one traveller chosen once', (t) async {
    final reg = FakeRegister([kAli, kSara]);
    final typed = [
      for (var n = 1; n <= 120; n++)
        InvoiceItem(title: 'Ziyarat day $n', unitPkr: 2500),
    ];
    await _open(t, reg, prefillItems: typed);
    expect(_lines(t), 120);
    final sw = Stopwatch()..start();
    await _tapKey(t, 'invoice-choose-travellers');
    // Offered a priced visa line; the 120 lines are what is billed.
    await _pick(t, ['P:AB1000001'], lines: false);
    final pickMs = sw.elapsedMilliseconds;
    var billed = 0;
    for (var i = 0; i < 120; i++) {
      if (_chip(t, i) == 'Ali Raza') billed++;
    }
    expect(billed, 120);
    final add = Stopwatch()..start();
    await _addLine(t);
    await _addLine(t);
    final addMs = add.elapsedMilliseconds;
    expect(_lines(t), 122);
    expect(_chip(t, 121), 'Ali Raza');
    expect(reg.loads, 1, reason: 'the register was asked once');
    // ignore: avoid_print
    print('TIMING 120 lines: register loads=${reg.loads}, '
        'choose+spread=${pickMs}ms, two Add line=${addMs}ms (debug, test)');
  });

  group('names once per invoice, and the size of one invoice (C-E8)', () {
    test('120 lines x 100 travellers: each name kept once; the lines fit',
        () {
      final items = [
        for (var n = 0; n < 120; n++)
          InvoiceItem(title: 'Ziyarat day $n', unitPkr: 2500, travellers: [
            for (var p = 1; p <= 100; p++)
              LineTraveller(
                  key: 'P:ZZ${1000000 + p}',
                  ref: 'row:${'a' * 32}',
                  name: 'Muhammad Abdullah Pilgrim $p'),
          ]),
      ];
      final before = invoiceLinesBytes(items);
      final once = namesOncePerInvoice(items);
      final after = invoiceLinesBytes(once);
      expect(before, greaterThan(kInvoiceLinesMaxBytes),
          reason: 'with a name on every line it would not fit');
      expect(after, lessThan(kInvoiceLinesMaxBytes));
      expect(once.first.travellers.every((t) => t.name.isNotEmpty), isTrue);
      expect(once[1].travellers.every((t) => t.name.isEmpty), isTrue);
      expect(once[1].travellers.first.ref, 'row:${'a' * 32}');
      // A reopened invoice still knows every name.
      final set = InvoiceTravellerSet()..seed(once);
      expect(set['P:ZZ1000007']!.name, 'Muhammad Abdullah Pilgrim 7');
    });
  });

  group('a service form given the invoice\'s travellers (C6)', () {
    InvoiceTravellerSet two() => InvoiceTravellerSet()
      ..add([
        InvoicePerson.fromRegister(kAli),
        InvoicePerson.fromRegister(kSara),
      ]);

    /// Opens [s] with [set]; the lines it gives are read from [got].
    Future<void> open(WidgetTester t, FakeRegister reg, InvoiceService s,
        InvoiceTravellerSet set, void Function(List<InvoiceItem>?) got) async {
      t.view.physicalSize = const Size(1200, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [travellerRegisterLoaderProvider.overrideWithValue(reg.call)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => FilledButton(
                onPressed: () async => got(await showInvoiceServiceForm(c, s,
                    airports: const [],
                    travellers: set,
                    pickMore: () async => null)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }

    testWidgets('a visa with two in the set: nothing loaded, one line '
        'billing both; a name taken out takes them off', (t) async {
      final reg = FakeRegister([kAli, kSara]);
      List<InvoiceItem>? lines;
      await open(t, reg, InvoiceService.visa, two(), (l) => lines = l);
      await t.enterText(find.byKey(const ValueKey('svc-visaType')), 'Umrah');
      await t.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('svc-fee')),
              matching: find.byType(TextField)),
          '45000');
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('svc-add')));
      await t.pumpAndSettle();
      expect(reg.loads, 0);
      expect(lines!.single.qty, 2);
      expect([for (final x in lines!.single.travellers) x.key],
          ['P:AB1000001', 'P:AB1000002']);

      await open(t, reg, InvoiceService.visa, two(), (l) => lines = l);
      await t.enterText(find.byKey(const ValueKey('svc-names')),
          'Ali Raza · AB1000001');
      await t.enterText(find.byKey(const ValueKey('svc-travellers')), '1');
      await t.enterText(find.byKey(const ValueKey('svc-visaType')), 'Umrah');
      await t.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('svc-fee')),
              matching: find.byType(TextField)),
          '45000');
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('svc-add')));
      await t.pumpAndSettle();
      expect([for (final x in lines!.single.travellers) x.key],
          ['P:AB1000001']);
      expect(reg.loads, 0);
    });

    testWidgets('a ticket: one line a passenger, each with its traveller',
        (t) async {
      final reg = FakeRegister([kAli, kSara]);
      List<InvoiceItem>? lines;
      await open(t, reg, InvoiceService.airTicket, two(), (l) => lines = l);
      String text(String key) =>
          t.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
      expect([text('svc-passenger-0'), text('svc-passport-0')],
          ['Ali Raza', 'AB1000001']);
      expect([text('svc-passenger-1'), text('svc-passport-1')],
          ['Sara Raza', 'AB1000002']);
      await t.enterText(find.byKey(const ValueKey('svc-from')), 'LHE');
      await t.enterText(find.byKey(const ValueKey('svc-to')), 'JED');
      for (final i in [0, 1]) {
        await t.enterText(
            find.descendant(
                of: find.byKey(ValueKey('svc-fare-$i')),
                matching: find.byType(TextField)),
            '210000');
      }
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('svc-add')));
      await t.tap(find.byKey(const ValueKey('svc-add')));
      await t.pumpAndSettle();
      expect(reg.loads, 0);
      expect(lines!.length, 2);
      expect([for (final l in lines!) l.travellers.single.key],
          ['P:AB1000001', 'P:AB1000002']);
      expect(lines!.first.toMap()['travellers'], [
        {'key': 'P:AB1000001', 'ref': '', 'name': 'Ali Raza'},
      ]);
    });
  });
}
