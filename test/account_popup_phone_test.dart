// The account popup and the chart of accounts on a phone. The head, the
// search and the hints of the card took the whole screen once the
// keyboard was open: on a 360 px phone no account of the chart was to be
// seen while typing, and Done took one nobody had looked at. On a low
// screen the head is one thin line now. Done is how a phone puts its
// keyboard away: it takes an account only when no other can be meant.
// "All accounts" and "Add new…" stay in sight when an account further
// down is chosen. Every name is made up.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/widgets/account_picker.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

final _options = [
  for (var i = 1; i <= 40; i++)
    PickOption('N$i', 'Test Company $i',
        subtitle: 'AG-${'$i'.padLeft(4, '0')} · 0300 ${1110000 + i}',
        tag: 'Travel agent'),
];
final _accounts = [
  for (var i = 1; i <= 40; i++)
    FinAccount(
        id: 'N$i',
        name: 'Test account $i',
        group: 'Test group',
        type: AccountType.values[(i - 1) ~/ 8]),
];

/// What the popup handed back.
final _handed = <String>[];

/// The two popups: its search, what its accounts are called, and the box
/// that opens it.
final _popups = <(String, String, String, Widget)>[
  (
    'the account popup',
    'picker-search',
    'test company',
    SearchPickerField(
        label: 'Agent *',
        value: 'N30',
        options: _options,
        onChanged: _handed.add),
  ),
  (
    'the chart of accounts',
    'account-search',
    'test account',
    AccountPickerField(
        accounts: _accounts, value: 'N30', onChanged: _handed.add),
  ),
];

/// A phone, and how high its keyboard is.
const _phones = <(String, Size, double)>[
  ('a small phone', Size(360, 640), 270),
  ('a phone', Size(390, 844), 336),
  ('a small phone turned sideways', Size(667, 375), 190),
  ('a phone turned sideways', Size(844, 390), 200),
];

Future<void> _open(WidgetTester t, Widget box, Size size) async {
  _handed.clear();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(body: Center(child: SizedBox(width: 320, child: box)))));
  await t.tap(find.byWidgetPredicate(
      (w) => w is SearchPickerField || w is AccountPickerField));
  await t.pumpAndSettle();
}

Future<void> _keyboard(WidgetTester t, double height) async {
  t.view.viewInsets = FakeViewPadding(bottom: height);
  await t.pumpAndSettle();
}

Future<void> _done(WidgetTester t) async {
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pumpAndSettle();
}

final _rows = find
    .byWidgetPredicate((w) => w is InkWell && '${w.key}'.contains('-option-'));

/// The rows a person sees whole: inside the list, over the keyboard.
List<String> _seen(WidgetTester t, double keyboard) {
  final list = t.getRect(find.byType(ListView));
  final floor = math.min(
      list.bottom, t.view.physicalSize.height - keyboard);
  return [
    for (final e in _rows.evaluate())
      if (t.getRect(find.byWidget(e.widget)) case final r
          when r.top >= list.top - .5 && r.bottom <= floor + .5)
        (e.widget.key! as ValueKey<String>).value.split('-option-').last,
  ];
}

/// The row Enter would take, as it is coloured; '-' for none.
String _marked(WidgetTester t) {
  for (final e in _rows.evaluate()) {
    if (e.findAncestorWidgetOfExactType<Material>()?.color == cc.gold100) {
      return (e.widget.key! as ValueKey<String>).value.split('-option-').last;
    }
  }
  return '-';
}

void main() {
  for (final (what, search, names, box) in _popups) {
    final field = find.byKey(ValueKey(search));
    for (final (phone, size, keyboard) in _phones) {
      testWidgets('$what on $phone: accounts are seen while typing',
          (t) async {
        await _open(t, box, size);
        await _keyboard(t, keyboard);
        expect(t.takeException(), isNull);
        // It opens on the account that is chosen.
        expect(_marked(t), 'N30');
        expect(_seen(t, keyboard), contains('N30'));
        await t.enterText(field, 'test');
        await t.pumpAndSettle();
        final seen = _seen(t, keyboard);
        expect(seen.length, greaterThanOrEqualTo(2), reason: '$seen');
        expect(seen.first, _marked(t));
        // Hints for keys a phone does not have take no room.
        expect(find.textContaining('Enter to choose'), findsNothing);
        // A phone must not turn a name or a code into a word it knows.
        final input = t.widget<TextField>(field);
        expect((input.autocorrect, input.enableSuggestions), (false, false));
        // The box typed in is the same one, and still has the cursor.
        final typed = t.widget<EditableText>(
            find.descendant(of: field, matching: find.byType(EditableText)));
        expect(typed.focusNode.hasFocus, isTrue);
        // The cross is there for a finger: 44 px each way.
        final cross = t.getCenter(find.byTooltip('Close'));
        await t.tapAt(cross + const Offset(21, 21));
        await t.pumpAndSettle();
        expect(field, findsNothing);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('$what with large letters on a small phone', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      for (final (_, size, keyboard) in _phones) {
        await _open(t, box, size);
        await _keyboard(t, keyboard);
        await t.enterText(field, 'test');
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$size');
        expect(_seen(t, keyboard).length, greaterThanOrEqualTo(2),
            reason: '$size');
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await _keyboard(t, 0);
      }
    });

    testWidgets('$what stays where a finger left it', (t) async {
      await _open(t, box, const Size(360, 640));
      await _keyboard(t, 270);
      // The chart opens in its middle, the other list at its top.
      final chart = search == 'account-search';
      await t.drag(find.byType(ListView), Offset(0, chart ? 600 : -600));
      await t.pumpAndSettle();
      final first = _seen(t, 270).first;
      expect(first, isNot('N30'));
      await _keyboard(t, 0);
      expect(_seen(t, 0).first, first);
    });

    testWidgets('$what: Done puts the keyboard away and takes none of '
        'several accounts', (t) async {
      for (final (_, size, keyboard) in _phones) {
        await _open(t, box, size);
        await _keyboard(t, keyboard);
        // Forty have this word, eleven this number.
        for (final typed in ['test', '3']) {
          await t.tap(field);
          await t.enterText(field, typed);
          await t.pumpAndSettle();
          await _done(t);
          await _keyboard(t, 0);
          expect(field, findsOneWidget, reason: '"$typed" and Done, $size');
          expect(_handed, isEmpty, reason: '"$typed" and Done, $size');
          await _keyboard(t, keyboard);
        }
        // Only one has this one.
        await t.tap(field);
        await t.enterText(field, '37');
        await t.pumpAndSettle();
        await _done(t);
        expect(field, findsNothing);
        expect(_handed, ['N37']);
        await _keyboard(t, 0);
      }
    });

    testWidgets('$what: Done does not take an account out of sight',
        (t) async {
      final (_, size, keyboard) = _phones[0];
      await _open(t, box, size);
      await _keyboard(t, keyboard);
      // The whole name of one; ten more begin with it.
      await t.enterText(field, '$names 3');
      await t.pumpAndSettle();
      expect(_marked(t), 'N3');
      // The list is looked through, then the keyboard is put away.
      await t.drag(find.byType(ListView), const Offset(0, -900));
      await t.pumpAndSettle();
      expect(_seen(t, keyboard), isNot(contains('N3')));
      await _done(t);
      await _keyboard(t, 0);
      expect(field, findsOneWidget);
      // What it would have taken is shown now, and can be taken.
      expect(_marked(t), 'N3');
      expect(_seen(t, 0), contains('N3'));
      await t.tap(field);
      await _keyboard(t, keyboard);
      await _done(t);
      expect(field, findsNothing);
      expect(_handed, ['N3']);
    });

    testWidgets('$what goes on when the phone is turned', (t) async {
      final (_, upright, low) = _phones[1];
      final (_, sideways, flat) = _phones[3];
      await _open(t, box, upright);
      await _keyboard(t, low);
      await t.enterText(field, '3');
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pumpAndSettle();
      final marked = _marked(t);
      for (final (size, keyboard) in [
        (sideways, flat),
        (upright, low),
        (upright, 0.0),
      ]) {
        t.view.physicalSize = size;
        await _keyboard(t, keyboard);
        final typed = t.widget<EditableText>(
            find.descendant(of: field, matching: find.byType(EditableText)));
        expect(typed.controller.text, '3');
        expect(typed.focusNode.hasFocus, isTrue);
        expect(_marked(t), marked);
        expect(_seen(t, keyboard), contains(marked));
        expect(t.takeException(), isNull);
      }
    });

    testWidgets('$what on a computer opens on the account chosen, with its '
        'head and its hints', (t) async {
      await _open(t, box, const Size(1440, 900));
      expect(find.textContaining('40 accounts · search by'), findsOneWidget);
      expect(find.text('Up and Down to move · Enter to choose · Esc to close'),
          findsOneWidget);
      expect(_seen(t, 0), contains('N30'));
      expect(_seen(t, 0).length, greaterThanOrEqualTo(8));
    });
  }

  testWidgets('"All accounts" and "Add new…" are in sight although an '
      'account far down is chosen', (t) async {
    final many = [
      for (var i = 1; i <= 60; i++)
        PickOption('N$i', 'Test Company $i',
            code: 'AG-${'$i'.padLeft(4, '0')}', tag: 'Travel agent'),
    ];
    for (final (size, keyboard) in const [
      (Size(390, 844), 0.0),
      (Size(390, 844), 336.0),
      (Size(360, 640), 0.0),
      (Size(360, 640), 270.0),
      (Size(844, 390), 0.0),
      (Size(844, 390), 200.0),
      (Size(1440, 900), 0.0),
    ]) {
      final why = '$size, keyboard $keyboard';
      Future<void> open() async {
        await _open(
            t,
            SearchPickerField(
                label: 'Show account',
                value: 'N40',
                noneLabel: 'All accounts',
                addLabel: 'Add new customer…',
                options: many,
                onChanged: _handed.add),
            size);
        await _keyboard(t, keyboard);
      }

      await open();
      expect(_seen(t, keyboard), containsAllInOrder([kPickerAddNew, '', 'N40']),
          reason: why);
      // The account chosen is the marked one still.
      expect(_marked(t), 'N40', reason: why);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      await t.tap(find.text('All accounts'));
      await t.pumpAndSettle();
      expect(_handed, [''], reason: why);
      await _keyboard(t, 0);
      // Every account is there, once, the others in their order.
      await open();
      await t.enterText(find.byKey(const ValueKey('picker-search')), 'company');
      await t.pumpAndSettle();
      expect(_seen(t, keyboard).take(2), ['N1', 'N2'], reason: why);
      expect(t.takeException(), isNull);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await _keyboard(t, 0);
    }
  });

  testWidgets('nothing found: it is said, and a new account is offered',
      (t) async {
    for (final (_, size, keyboard) in _phones) {
      await _open(
          t,
          SearchPickerField(
              label: 'Customer *',
              value: '',
              addLabel: 'Add new customer…',
              options: _options,
              onChanged: _handed.add),
          size);
      await _keyboard(t, keyboard);
      await t.enterText(
          find.byKey(const ValueKey('picker-search')), 'xyzzy');
      await t.pumpAndSettle();
      final said = find.byKey(const ValueKey('picker-none')).hitTestable();
      expect(t.widget<Text>(said).data, 'Nothing matches "xyzzy".',
          reason: '$size');
      expect(_seen(t, keyboard), [kPickerAddNew], reason: '$size');
      // Done does not open the form of a new customer.
      await _done(t);
      expect(_handed, isEmpty, reason: '$size');
      expect(t.takeException(), isNull);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await _keyboard(t, 0);
    }
  });

  testWidgets('with the keyboard away every kind has a button for a finger',
      (t) async {
    await _open(t, _popups[1].$4, const Size(360, 640));
    for (final kind in ['All', 'Assets', 'Liabilities', 'Income']) {
      final chip = find.ancestor(
          of: find.text(kind), matching: find.byType(ChoiceChip));
      expect(t.getSize(chip).height, greaterThanOrEqualTo(44), reason: kind);
    }
    expect(_seen(t, 0).length, greaterThanOrEqualTo(4));
    expect(t.takeException(), isNull);
  });

  testWidgets('a list of none and a list of one say so', (t) async {
    for (final (n, said) in [(0, '0 accounts'), (1, '1 account')]) {
      for (final (size, keyboard) in [
        (const Size(360, 640), 0.0),
        (const Size(360, 640), 270.0),
        (const Size(844, 390), 200.0),
      ]) {
        await _open(
            t,
            SearchPickerField(
                label: 'Agent *',
                value: '',
                options: _options.take(n).toList(),
                onChanged: (_) {}),
            size);
        await _keyboard(t, keyboard);
        // Sideways the search stands where the count was.
        if (size.height > 500) {
          expect(find.textContaining(said, findRichText: true),
              findsOneWidget);
        }
        final none = find.byKey(const ValueKey('picker-none'));
        expect(none, n == 0 ? findsOneWidget : findsNothing);
        // The accounts may still be on their way, and an open popup does
        // not fill itself.
        if (n == 0) {
          expect(t.widget<Text>(none).data, contains('open it again'));
        }
        expect(_rows, findsNWidgets(n));
        expect(t.takeException(), isNull);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await _keyboard(t, 0);
      }
    }
  });

  testWidgets('one kind of account can still be asked for', (t) async {
    for (final (_, size, keyboard) in _phones) {
      await _open(
          t,
          AccountPickerField(
              accounts: _accounts, value: '', onChanged: (_) {}),
          size);
      await _keyboard(t, keyboard);
      final kinds = find.byKey(const ValueKey('account-kinds'));
      expect(t.getSize(kinds).shortestSide, greaterThanOrEqualTo(44));
      await t.tap(kinds);
      await t.pumpAndSettle();
      await t.tap(find.text('Income').last);
      await t.pumpAndSettle();
      expect(_seen(t, keyboard).first, 'N25');
      expect(find.byKey(const ValueKey('account-option-N24')), findsNothing);
      // The button says that the list is not the whole chart.
      expect(find.descendant(of: kinds, matching: find.text('Income')),
          findsOneWidget);
      await t.enterText(
          find.byKey(const ValueKey('account-search')), 'account 3');
      await t.pumpAndSettle();
      expect(_seen(t, keyboard), hasLength(greaterThanOrEqualTo(2)));
      await t.enterText(find.byKey(const ValueKey('account-search')), 'rent');
      await t.pumpAndSettle();
      expect(find.text('No account matches "rent" under Income.'),
          findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await _keyboard(t, 0);
    }
  });
}
