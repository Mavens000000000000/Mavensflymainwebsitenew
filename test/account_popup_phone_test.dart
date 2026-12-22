// The account popup and the chart of accounts on a phone. The head, the
// search and the hints of the card took the whole screen once the
// keyboard was open: on a 360 px phone no account of the chart was to be
// seen while typing, and Done took one nobody had looked at. On a low
// screen the head is one thin line now. Every name is made up.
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

/// The two popups: what opens each, and its search.
final _popups = <(String, String, Widget)>[
  (
    'the account popup',
    'picker-search',
    SearchPickerField(
        label: 'Agent *',
        value: 'N30',
        options: _options,
        onChanged: (_) {}),
  ),
  (
    'the chart of accounts',
    'account-search',
    AccountPickerField(accounts: _accounts, value: 'N30', onChanged: (_) {}),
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
  for (final (what, search, box) in _popups) {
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
      await t.drag(find.byType(ListView), const Offset(0, 600));
      await t.pumpAndSettle();
      final first = _seen(t, 270).first;
      expect(first, isNot('N30'));
      await _keyboard(t, 0);
      expect(_seen(t, 0).first, first);
    });

    testWidgets('$what: Done does not take an account out of sight',
        (t) async {
      final (_, size, keyboard) = _phones[0];
      await _open(t, box, size);
      await _keyboard(t, keyboard);
      await t.enterText(field, 'test');
      await t.pumpAndSettle();
      final marked = _marked(t);
      // The list is looked through, then the keyboard is put away.
      await t.drag(find.byType(ListView), const Offset(0, -900));
      await t.pumpAndSettle();
      expect(_seen(t, keyboard), isNot(contains(marked)));
      await t.testTextInput.receiveAction(TextInputAction.done);
      await _keyboard(t, 0);
      expect(field, findsOneWidget);
      // What it would have taken is shown now, and can be taken.
      expect(_marked(t), marked);
      expect(_seen(t, 0), contains(marked));
      await t.tap(field);
      await _keyboard(t, keyboard);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(field, findsNothing);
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

  testWidgets('with the keyboard away every kind has a button for a finger',
      (t) async {
    await _open(t, _popups[1].$3, const Size(360, 640));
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
        expect(find.byKey(const ValueKey('picker-none')),
            n == 0 ? findsOneWidget : findsNothing);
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
