// The account popup went live on 22 December and could put money on an
// account nobody had chosen: a code typed in full also brought every
// account with the same digits, and Enter took the first of them; Enter,
// or Done on a phone, with nothing typed took the first row; a mouse
// lying still moved the choice. The vendor box of the costing and booking
// forms showed no vendors at all, and "New traveller" never showed the
// account that was chosen. Every name, code and number here is made up.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/booking_cost_link.dart';
import 'package:mavensfly/features/admin/posting_dialog.dart';
import 'package:mavensfly/features/admin/traveller_register.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

/// Agents, customers and vendors each number their own accounts, so one
/// number is on three of them, and a telephone can hold it too.
const _mixed = [
  PickOption('A1', 'Test Tours One',
      subtitle: 'AG-0001 · 0300 1110001', tag: 'Travel agent'),
  PickOption('A2', 'Test Tours Two',
      subtitle: 'AG-0002 · 0300 0001222', tag: 'Travel agent'),
  PickOption('C1', 'Test Person One',
      subtitle: 'CU-0001 · 0300 1113331', tag: 'Customer'),
  PickOption('C2', 'Test Person Two',
      subtitle: 'CU-0002 · 0300 1114442', tag: 'Customer'),
  PickOption('V1', 'Test Hotels One', subtitle: 'VN-0001', tag: 'Vendor'),
  PickOption('V2', 'Test Hotels Two', subtitle: 'VN-0002', tag: 'Vendor'),
];

final _search = find.byKey(const ValueKey('picker-search'));
Finder _row(String id) => find.byKey(ValueKey('picker-option-$id'));

/// The account the box holds, and every choice the popup handed back.
var _value = '';
final _handed = <String>[];

Widget _app(Widget child) => ProviderScope(
    child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
            body: Padding(
                padding: const EdgeInsets.all(24),
                child: Align(alignment: Alignment.topCenter, child: child)))));

void _size(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// One account box; [value] is chosen already.
Future<void> _box(WidgetTester t,
    {List<PickOption> options = _mixed,
    String value = '',
    String? none,
    String? add,
    double top = 0}) async {
  _size(t, const Size(1400, 900));
  _value = value;
  _handed.clear();
  await t.pumpWidget(_app(Padding(
    padding: EdgeInsets.only(top: top),
    child: SizedBox(
        width: 320,
        child: StatefulBuilder(
            builder: (_, set) => SearchPickerField(
                key: const ValueKey('box'),
                label: 'Account',
                value: _value,
                noneLabel: none,
                addLabel: add,
                options: options,
                onChanged: (v) {
                  _handed.add(v);
                  set(() => _value = v);
                }))),
  )));
  await t.pumpAndSettle();
}

Future<void> _open(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('box')));
  await t.pumpAndSettle();
  expect(_search, findsOneWidget);
}

/// Enter on a computer, Done on a phone.
Future<void> _enter(WidgetTester t) async {
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pumpAndSettle();
}

Future<void> _type(WidgetTester t, String text) async {
  await t.enterText(_search, text);
  await t.pumpAndSettle();
}

/// The row Enter would take, as it is coloured; '-' for none.
String _marked(WidgetTester t) {
  for (final e in find
      .byWidgetPredicate((w) => w is InkWell && '${w.key}'.contains('picker-option-'))
      .evaluate()) {
    final row = e.findAncestorWidgetOfExactType<Material>();
    if (row?.color == cc.gold100) {
      return (e.widget.key! as ValueKey<String>)
          .value
          .substring('picker-option-'.length);
    }
  }
  return '-';
}

String _texts(WidgetTester t, Finder f) => t
    .widgetList<Text>(find.descendant(of: f, matching: find.byType(Text)))
    .map((x) => x.data ?? x.textSpan!.toPlainText())
    .join(' | ');

void main() {
  group('typing', () {
    testWidgets('a code typed in full chooses exactly that account',
        (t) async {
      for (final (typed, id) in const [
        ('AG-0001', 'A1'),
        ('CU-0001', 'C1'),
        ('VN-0001', 'V1'),
        ('AG-0002', 'A2'),
        ('CU-0002', 'C2'),
        ('VN-0002', 'V2'),
        // Small letters, a code pasted with the blanks around it, and a
        // code with its name as the closed box shows them.
        ('cu-0001', 'C1'),
        ('  VN-0002 ', 'V2'),
        ('CU-0002 · Test Person Two', 'C2'),
      ]) {
        await _box(t);
        await _open(t);
        await _type(t, typed);
        expect(_marked(t), id, reason: '"$typed" marks another account');
        await _enter(t);
        expect(_handed, [id], reason: '"$typed" and Enter');
      }
    });

    testWidgets('a vendor code is not looked for in telephone numbers',
        (t) async {
      // As on the cost steps: the first vendor's number begins 0300 12.
      await _box(t, options: const [
        PickOption('V3', 'Alpha Test Hotels',
            subtitle: '0300 1200000', tag: 'VN-0003'),
        PickOption('V12', 'Zeta Test Hotels',
            subtitle: '0300 0000000', tag: 'VN-0012'),
      ]);
      await _open(t);
      await _type(t, 'VN-0012');
      expect(_row('V3'), findsNothing);
      await _enter(t);
      expect(_value, 'V12');
    });

    testWidgets('part of a telephone number still finds the account',
        (t) async {
      for (final (typed, id) in const [
        ('1113331', 'C1'),
        ('0300 111 4442', 'C2'),
        ('0300-0001222', 'A2'),
        ('(0300) 0001222', 'A2'),
      ]) {
        await _box(t);
        await _open(t);
        await _type(t, typed);
        expect(_row(id), findsOneWidget, reason: typed);
        await _enter(t);
        expect(_value, id, reason: typed);
      }
    });

    testWidgets('the marked row is in sight after the list was scrolled',
        (t) async {
      await _box(t, options: [
        for (var i = 1; i <= 400; i++)
          PickOption('N$i', 'Test Company $i',
              subtitle: 'AG-${'$i'.padLeft(4, '0')}'),
      ]);
      await _open(t);
      await t.drag(find.byType(ListView), const Offset(0, -9000));
      await t.pumpAndSettle();
      expect(_row('N1'), findsNothing);
      // Every account matches: the list is as long as before.
      await _type(t, 'test');
      expect(_marked(t), 'N1');
      expect(_row('N1').hitTestable(), findsOneWidget);
    });
  });

  group('Enter with nothing typed', () {
    for (final (none, add) in const [
      (null, null),
      ('No vendor cost', null),
      (null, 'Add new vendor…'),
      ('No vendor cost', 'Add new vendor…'),
    ]) {
      final list = [
        if (none != null) 'a "none" row',
        if (add != null) 'an "add new" row',
      ].join(' and ');
      testWidgets(
          'keeps the account already chosen'
          '${list.isEmpty ? '' : ', in a list with $list'}', (t) async {
        await _box(t, value: 'C2', none: none, add: add);
        await _open(t);
        expect(_marked(t), 'C2');
        await _enter(t);
        expect(_search, findsNothing);
        expect(_value, 'C2');
        // Not chosen again either: a form that fills itself from the
        // account must not overwrite what was typed there.
        expect(_handed, isEmpty);
      });
    }

    testWidgets('keeps it also after a word was typed and cleared',
        (t) async {
      await _box(t, value: 'C2', none: 'No vendor cost');
      for (final clear in [
        () => t.tap(find.byTooltip('Clear')),
        () => t.enterText(_search, ''),
      ]) {
        await _open(t);
        await _type(t, 'tours');
        expect(_marked(t), 'A1');
        await clear();
        await t.pumpAndSettle();
        expect(_marked(t), 'C2');
        await _enter(t);
        expect(_value, 'C2');
      }
    });

    for (final (none, add) in const [
      (null, null),
      ('No vendor cost', 'Add new vendor…'),
    ]) {
      testWidgets(
          'does nothing when no account is chosen'
          '${none == null ? '' : ', with both extra rows'}', (t) async {
        await _box(t, none: none, add: add);
        await _open(t);
        expect(_marked(t), '-');
        await _enter(t);
        expect(_handed, isEmpty);
        expect(_search, findsOneWidget);
        // The cursor is still in the search box: typing goes on there.
        final box = t.widget<EditableText>(
            find.descendant(of: _search, matching: find.byType(EditableText)));
        expect(box.focusNode.hasFocus, isTrue);
        await _type(t, 'CU-0002');
        await _enter(t);
        expect(_value, 'C2');
      });
    }

    testWidgets('Down goes on from the account already chosen', (t) async {
      await _box(t, value: 'C1');
      await _open(t);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pumpAndSettle();
      expect(_marked(t), 'C2');
      await _enter(t);
      expect(_value, 'C2');
    });
  });

  testWidgets('Esc, the cross and a tap outside keep the account',
      (t) async {
    await _box(t, value: 'C2', none: 'No vendor cost');
    for (final (how, close) in [
      ('Esc', () => t.sendKeyEvent(LogicalKeyboardKey.escape)),
      ('the cross', () => t.tap(find.byTooltip('Close'))),
      ('a tap outside', () => t.tapAt(const Offset(6, 890))),
    ]) {
      for (final typed in ['', 'tours']) {
        await _open(t);
        if (typed.isNotEmpty) await _type(t, typed);
        await close();
        await t.pumpAndSettle();
        expect(_search, findsNothing, reason: how);
        expect(_value, 'C2', reason: how);
        expect(_handed, isEmpty, reason: how);
      }
    }
  });

  testWidgets('a mouse at rest does not move the mark, a moving one does',
      (t) async {
    await _box(t, top: 420, options: [
      for (var i = 1; i <= 30; i++)
        PickOption('F$i', 'First Test Firm $i',
            subtitle: 'AG-${'$i'.padLeft(4, '0')}'),
      for (var i = 1; i <= 12; i++)
        PickOption('N$i', 'Noon Test Tours $i',
            subtitle: 'AG-${'${i + 100}'.padLeft(4, '0')}'),
    ]);
    // The hand clicks the box and stays there; the popup opens under it.
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    final at = t.getCenter(find.byKey(const ValueKey('box')));
    await mouse.addPointer(location: at);
    addTearDown(mouse.removePointer);
    await t.pump();
    await mouse.down(at);
    await mouse.up();
    await t.pumpAndSettle();
    await _type(t, 'noon');
    expect(_marked(t), 'N1');
    // The hand moves on to the third row.
    await mouse.moveTo(t.getCenter(_row('N3')));
    await t.pumpAndSettle();
    expect(_marked(t), 'N3');
    // The next letter starts again at the first match, under the same
    // mouse, and Enter takes that.
    await _type(t, 'noon t');
    expect(_marked(t), 'N1');
    await _enter(t);
    expect(_value, 'N1');
  });

  group('the posting window', () {
    const agents = [
      PostingAgent('AG1', 'Test Tours One', code: 'AG-0001'),
      PostingAgent('AG2', 'Test Tours Two', code: 'AG-0002'),
    ];
    final row = PostingRow.fromJson(const {
      'id': '1',
      'line': 1,
      'fields': {
        'name': 'Test Traveller One',
        'passportNumber': 'ZZ1000001',
        'salePkr': 45000,
      },
      'agentId': 'AG2',
      'agentName': 'Test Tours Two',
      'status': {'import': 'Imported', 'allocation': 'Allocated'},
    });

    Future<PostingRequest? Function()> open(WidgetTester t) async {
      _size(t, const Size(1500, 1050));
      PostingRequest? sent;
      await t.pumpWidget(_app(Builder(
          builder: (c) => TextButton(
              onPressed: () async => sent = await showDialog<PostingRequest>(
                  context: c,
                  builder: (_) => PostToAccountDialog(
                      board: PostingBoard(
                        service: 'hotel',
                        fields: const [
                          PostingField('name', 'Passenger name', 'text', true),
                          PostingField('passportNumber', 'Passport number',
                              'passport', true),
                        ],
                        template: const [],
                        rows: [row],
                        agents: agents,
                        batches: const [],
                        services: const ['hotel'],
                        canImport: true,
                        canPost: true,
                      ),
                      rows: [row])),
              child: const Text('open')))));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      return () => sent;
    }

    final agent = find.byKey(const ValueKey('post-agent-false'));

    testWidgets('looking into the agent popup and pressing Enter changes '
        'nothing that is posted', (t) async {
      final sent = await open(t);
      await t.tap(agent);
      await t.pumpAndSettle();
      await _enter(t);
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(sent()!.agentId, 'AG2');
    });

    testWidgets('a second quick Enter does not close the window behind',
        (t) async {
      final sent = await open(t);
      await t.tap(agent);
      await t.pumpAndSettle();
      await t.enterText(_search, 'AG-0001');
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump(const Duration(milliseconds: 20));
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(_search, findsNothing);
      expect(find.byKey(const ValueKey('post-confirm')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(sent()!.agentId, 'AG1');
    });
  });

  group('the vendor box', () {
    const vendors = <VendorName>[
      (id: 'v1', name: 'Test Hotel House', code: 'VN-0001', city: 'Makkah', services: ['hotels']),
      (id: 'v2', name: 'Test Hotel Towers', code: 'VN-0002', city: 'Madinah', services: ['hotels']),
      (id: 'v3', name: 'Test Bus Line', code: 'VN-0003', city: 'Jeddah', services: ['transport']),
    ];
    final box = find.byKey(const ValueKey('vendor-field'));

    Future<({TextEditingController name, List<String> ids})> pump(
        WidgetTester t,
        {Future<List<VendorName>> Function()? list,
        bool mayAdd = true}) async {
      _size(t, const Size(900, 900));
      final name = TextEditingController();
      final ids = <String>[];
      await t.pumpWidget(ProviderScope(
          overrides: [
            vendorNamesProvider
                .overrideWith((ref) => list?.call() ?? Future.value(vendors)),
            vendorCanAddProvider.overrideWith((ref) async => mayAdd),
            vendorAdderProvider.overrideWithValue((name, service,
                    {city = '', phone = ''}) async =>
                (id: 'v9', name: name)),
          ],
          child: _app(VendorField(
              controller: name, service: 'hotel', onPicked: ids.add))));
      await t.pump();
      await t.pump();
      return (name: name, ids: ids);
    }

    String searched(WidgetTester t) => t
        .widget<EditableText>(
            find.descendant(of: _search, matching: find.byType(EditableText)))
        .controller
        .text;

    testWidgets('a tap opens the vendors, this service first', (t) async {
      final got = await pump(t);
      await t.tap(box);
      await t.pumpAndSettle();
      expect(_search, findsOneWidget);
      expect(searched(t), '');
      final tops = [
        for (final id in ['v1', 'v2', 'v3']) t.getTopLeft(_row(id)).dy,
      ];
      expect(tops[0] < tops[1] && tops[1] < tops[2], isTrue);
      // The same name and the same id as the list under the box gave.
      await t.tap(_row('v2'));
      await t.pumpAndSettle();
      expect(got.name.text, 'Test Hotel Towers');
      expect(got.ids, ['v2']);
      // Opened again, the box holds a vendor: all of them are shown.
      await t.tap(box);
      await t.pumpAndSettle();
      expect(searched(t), '');
      expect(_row('v3'), findsOneWidget);
    });

    testWidgets('what is typed goes on in the search', (t) async {
      final got = await pump(t);
      await t.enterText(box, 'VN-0002');
      await t.pumpAndSettle();
      await t.tap(box);
      await t.pumpAndSettle();
      expect(searched(t), 'VN-0002');
      expect(_row('v1'), findsNothing);
      await _enter(t);
      expect((got.name.text, got.ids.last), ('Test Hotel Towers', 'v2'));
    });

    testWidgets('it waits for the list, and opens once', (t) async {
      final gate = Completer<List<VendorName>>();
      await pump(t, list: () => gate.future);
      await t.tap(box);
      await t.pump();
      // Nobody is told "nothing matches" before the list has come.
      expect(_search, findsNothing);
      expect(find.byKey(const ValueKey('vendor-loading')), findsOneWidget);
      // The hand is quicker than the server.
      await t.tap(box);
      await t.pump();
      gate.complete(vendors);
      await t.pumpAndSettle();
      expect(_search, findsOneWidget);
      expect(_row('v2'), findsOneWidget);
      expect(find.byKey(const ValueKey('vendor-loading')), findsNothing);
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      expect(_search, findsNothing);
    });

    // A refusal is said at once. A line that is down may come back: the
    // list goes on trying, and the box says so after ten seconds.
    for (final (what, fault, wait) in [
      ('the server refuses', StateError('not authorised'), 0),
      ('the line is down', Exception('Failed to fetch'), 10),
    ]) {
      testWidgets('it says so when $what, and tries again on a tap',
          (t) async {
        var down = true;
        await pump(t,
            list: () async => down ? throw fault : vendors);
        await t.tap(box);
        await t.pump();
        await t.pump(Duration(seconds: wait));
        await t.pump();
        expect(_search, findsNothing);
        expect(find.textContaining('The vendor list could not be loaded'),
            findsOneWidget);
        // Read, and tapped again.
        await t.pump(const Duration(seconds: 1));
        down = false;
        await t.tap(box);
        await t.pumpAndSettle();
        expect(_row('v2'), findsOneWidget);
        expect(find.textContaining('could not be loaded'), findsNothing);
      });
    }

    testWidgets('a vendor that is not there can be added', (t) async {
      final got = await pump(t);
      await t.tap(box);
      await t.pumpAndSettle();
      await _type(t, 'New Test Hotels');
      expect(find.text('Add new vendor…'), findsOneWidget);
      await t.tap(find.text('Add new vendor…'));
      await t.pumpAndSettle();
      // The name need not be typed twice.
      final asked = t.widget<TextField>(
          find.byKey(const ValueKey('vendor-new-name')));
      expect(asked.controller!.text, 'New Test Hotels');
      await t.tap(find.byKey(const ValueKey('vendor-new-save')));
      await t.pumpAndSettle();
      expect((got.name.text, got.ids.last), ('New Test Hotels', 'v9'));
    });

    testWidgets('a login that may not add is not offered it', (t) async {
      await pump(t, mayAdd: false);
      await t.tap(box);
      await t.pumpAndSettle();
      expect(find.text('Add new vendor…'), findsNothing);
      await _type(t, 'New Test Hotels');
      expect(find.text('Add new vendor…'), findsNothing);
      expect(
          t.widget<Text>(find.byKey(const ValueKey('picker-none'))).data,
          'Nothing matches "New Test Hotels". '
          'Ask Accounts or your manager to add this vendor.');
    });

    testWidgets('a cost is saved with the vendor whose code was typed',
        (t) async {
      _size(t, const Size(1200, 1100));
      final api = _Costs();
      const c = BookingComponent(id: 'c1', kind: 'hotel');
      const b = ConfirmedBooking(
          number: 'BK-1', customerName: 'Test Person', components: [c]);
      await t.pumpWidget(ProviderScope(
          overrides: [
            bookingCostsApiProvider.overrideWithValue(api),
            vendorNamesProvider.overrideWith((ref) async => vendors),
            vendorCanAddProvider.overrideWith((ref) async => false),
          ],
          child: _app(const BookingCostLinkDialog(b: b, c: c))));
      await t.pumpAndSettle();
      await t.tap(box);
      await t.pumpAndSettle();
      await _type(t, 'VN-0002');
      await _enter(t);
      await t.enterText(
          find.byKey(const ValueKey('cost-link-new-pkr')), '40000');
      final save = find.byKey(const ValueKey('cost-link-new-save'));
      await t.ensureVisible(save);
      await t.pumpAndSettle();
      await t.tap(save);
      await t.pumpAndSettle();
      expect(api.saved, ['BK-1 c1 40000 v2 Test Hotel Towers']);
    });
  });

  testWidgets('New traveller shows the account that was chosen', (t) async {
    _size(t, const Size(900, 900));
    final api = _Lists();
    await t.pumpWidget(_app(Builder(
        builder: (c) => FilledButton(
            onPressed: () => typeNewTraveller(c, api),
            child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final box = find.byKey(const ValueKey('new-traveller-account'));
    expect(_texts(t, box), contains('Cash sale'));
    await t.tap(box);
    await t.pumpAndSettle();
    await t.tap(_row('AG1'));
    await t.pumpAndSettle();
    expect(_texts(t, box), contains('Test Tours One'));
    await t.enterText(
        find.byKey(const ValueKey('new-traveller-name')), 'Test Person Nine');
    await t.tap(find.byKey(const ValueKey('new-traveller-save')));
    await t.pumpAndSettle();
    expect(api.saved, ['AG1 Test Person Nine']);
  });
}

class _Costs implements BookingCostsApi {
  final saved = <String>[];
  @override
  Future<Map<String, BookingCosts>> all() async => const {};
  @override
  Future<List<VendorBill>> vendorBills(String vendorId) async => const [];
  @override
  Future<void> setComponentCost(String booking, String component, num pkr,
          {({String currency, String amount, String rate})? fx,
          String vendorId = '',
          String vendorName = ''}) async =>
      saved.add('$booking $component $pkr $vendorId $vendorName');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Lists implements TravellerListApi {
  final saved = <String>[];
  @override
  Future<List<TravellerAccount>> accounts() async => const [
        TravellerAccount(id: 'cash', name: 'Cash sale', type: 'cash'),
        TravellerAccount(id: 'AG1', name: 'Test Tours One', type: 'agent'),
      ];
  @override
  Future<({int added, int skipped})> importRows(String accountId,
      {required String source, required List<TravellerDraft> rows}) async {
    saved.add('$accountId ${rows.single.name}');
    return (added: 1, skipped: 0);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
