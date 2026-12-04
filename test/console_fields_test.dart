/// Console redesign batch S2 — the shared number box in interim mode
/// (D2 §3.6; owner answer D3-Q6 "(a) Yes; nothing that saves correctly
/// today changes"). S3 and S4 add their rows to the same tables.
///
/// The property that matters most: whenever the box AGREES, the value
/// the screen saves is exactly what its own parse gave before batch S2,
/// so Save goes ahead with the same type and value as today.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/widgets/console_fields.dart';

/// The parse the booking dialogs use today (booking_detail.dart).
int today(String t) => int.tryParse(t.trim()) ?? 0;

NumberReading money(String t, {String zeroNote = ''}) =>
    readTypedNumber(t, screenParse: today, zeroNote: zeroNote);

NumberReading count(String t) =>
    readTypedNumber(t, screenParse: today, kind: NumberKind.count);

void main() {
  group('the money box against today\'s parse (int.tryParse(t.trim()) ?? 0)',
      () {
    // (typed, agrees, line) — the reading table of PLAN-batch-S2-final
    // section 2.2 and 2.2a.
    const rows = <(String, bool, String)>[
      ('85000', true, 'Will be saved as Rs 85,000'),
      (' 85000 ', true, 'Will be saved as Rs 85,000'),
      ('+500', true, 'Will be saved as Rs 500'),
      ('00500', true, 'Will be saved as Rs 500'),
      ('-500', true, 'Will be saved as (Rs 500)'),
      ('0', true, 'Will be saved as Rs 0'),
      ('', true, 'Will be saved as Rs 0'),
      ('85,000', false,
          'This box would save Rs 0 for "85,000". Type it as 85000.'),
      ('85 000', false,
          'This box would save Rs 0 for "85 000". Type it as 85000.'),
      ('4,50,000', false,
          'This box would save Rs 0 for "4,50,000". Type it as 450000.'),
      ('25000.00', false,
          'This box would save Rs 0 for "25000.00". Type it as 25000.'),
      ('25000.50', false,
          'This box would save Rs 0 for "25000.50". Type whole rupees '
              'only, without paisa, for example 25000.'),
      ('85,000.50', false,
          'This box would save Rs 0 for "85,000.50". Type whole rupees '
              'only, without paisa, for example 85000.'),
      ('85000.', false,
          'This box would save Rs 0 for "85000.". Type it as 85000.'),
      ('Rs 25,000', false,
          'This box would save Rs 0 for "Rs 25,000". Type it as 25000.'),
      ('PKR 25000', false,
          'This box would save Rs 0 for "PKR 25000". Type it as 25000.'),
      ('85000/-', false,
          'This box would save Rs 0 for "85000/-". Type it as 85000.'),
      ('-25,000', false,
          'This box would save Rs 0 for "-25,000". Type it as -25000.'),
      ('25k', false,
          'This box would save Rs 0 for "25k". Type the amount in figures '
              'only, for example 85000.'),
      ('1e3', false,
          'This box would save Rs 0 for "1e3". Type the amount in figures '
              'only, for example 85000.'),
      ('1,5', false,
          'This box would save Rs 0 for "1,5". Type the amount in figures '
              'only, for example 85000.'),
      // Arabic-Indic (U+0660-0669) and Urdu (U+06F0-06F9) digits.
      ('٨٥٠٠٠', false,
          'This box would save Rs 0 for "٨٥٠٠٠". '
              'Type the amount in figures only, for example 85000.'),
      ('۸۵۰۰۰', false,
          'This box would save Rs 0 for "۸۵۰۰۰". '
              'Type the amount in figures only, for example 85000.'),
      // Dart reads hex: today this saves 16, so it still does, and the
      // line says the value (B-S2-1: nothing that saves correctly today
      // stops).
      ('0x10', true, 'Will be saved as Rs 16'),
      ('-0x10', true, 'Will be saved as (Rs 16)'),
      // Above 2^53 - 1 a hex number cannot be read exactly everywhere.
      ('0x20000000000000', false,
          'This box would save Rs 9,007,199,254,740,992 for '
              '"0x20000000000000". Type the amount in figures only, for '
              'example 85000.'),
      // A whole number is compared digit for digit at any length: 16
      // digits below 2^53 save exactly today, and still do (B-S2-1).
      ('1234567890123456', true,
          'Will be saved as Rs 1,234,567,890,123,456'),
      // Too long for today's parse: it saved 0.
      ('12345678901234567890', false,
          'This box would save Rs 0 for "12345678901234567890". This box '
              'cannot store it as typed.'),
      // A decimal is limited to 15 significant digits.
      ('1234567890123456.5', false,
          'This box cannot check a number as long as "1234567890123456.5". '
              'Type at most 15 digits.'),
    ];
    for (final (typed, agrees, line) in rows) {
      test('"$typed"', () {
        final r = money(typed);
        expect(r.agrees, agrees, reason: r.line);
        expect(r.line, line);
        expect(r.saved, today(typed),
            reason: 'saved is always the screen\'s own parse');
      });
    }

    test('a number the browser cannot hold exactly stops (above 2^53)',
        () {
      // In the browser int.tryParse("9007199254740993") gives
      // 9007199254740992: the digits differ, so the box stops.
      num? browser(String t) => t.trim() == '9007199254740993'
          ? 9007199254740992
          : today(t);
      final r = readTypedNumber('9007199254740993', screenParse: browser);
      expect(r.agrees, isFalse);
      expect(r.line,
          'This box would save Rs 9,007,199,254,740,992 for '
          '"9007199254740993". This box cannot store it as typed.');
      // …and a whole double the parse gives exactly agrees.
      expect(
          readTypedNumber('9007199254740992',
                  screenParse: (t) => double.tryParse(t.trim()))
              .agrees,
          isTrue);
    });

    test('15 digits is still compared exactly and agrees', () {
      final r = money('123456789012345');
      expect(r.agrees, isTrue);
      expect(r.line, 'Will be saved as Rs 123,456,789,012,345');
    });

    test('agrees only when the value saved equals the value typed', () {
      // The property, over every row and some more: whenever the box
      // agrees, the screen saves its own parse — unchanged — and that
      // equals the strict reading of the text.
      final texts = [
        for (final (t, _, _) in rows) t,
        '1', '10', '999999', '-0', '+0', '007', ' 12 ', '12 ', '1 000',
        '1,000,000', '0.0', '.5', '5.', '--5', '+-5', 'Rs. 100', 'rs100',
      ];
      for (final t in texts) {
        final r = money(t);
        if (!r.agrees) continue;
        expect(r.saved, today(t), reason: t);
        final digits = t.trim();
        if (digits.isNotEmpty) {
          expect(num.parse(digits), r.saved, reason: t);
        }
      }
    });

    test('the zero note follows a 0, and only a 0', () {
      expect(money('', zeroNote: ': no refund owed').line,
          'Will be saved as Rs 0: no refund owed');
      expect(money('0', zeroNote: ': no refund owed').line,
          'Will be saved as Rs 0: no refund owed');
      expect(money('25000', zeroNote: ': no refund owed').line,
          'Will be saved as Rs 25,000');
    });

    test('"Type it as" is offered only when typing it that way saves it',
        () {
      // A screen that strips every non-digit (the deal value's parse):
      // "-5000" would save 5000, and "Type it as -5000" would loop.
      int strip(String v) =>
          int.tryParse(v.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      final r = readTypedNumber('-5000', screenParse: strip);
      expect(r.agrees, isFalse);
      expect(r.line,
          'This box would save Rs 5,000 for "-5000". This box cannot store '
          'it as typed.');
      // …and a grouped number that the same parse reads right agrees.
      expect(readTypedNumber('450,000', screenParse: strip).agrees, isTrue);
      expect(readTypedNumber('185000.50', screenParse: strip).line,
          'This box would save Rs 18,500,050 for "185000.50". Type whole '
          'rupees only, without paisa, for example 185000.');
    });

    test('blank means what the screen says it means (S4: no value)', () {
      final r = readTypedNumber('',
          screenParse: (t) => t.trim().isEmpty ? null : double.tryParse(t),
          blankLine: 'Will be removed');
      expect(r.agrees, isTrue);
      expect(r.line, 'Will be removed');
    });

    test('a decimal reading is compared with a decimal parse exactly', () {
      final r = readTypedNumber('74.50',
          screenParse: (t) => double.tryParse(t.trim()),
          format: (v) => 'PKR $v');
      expect(r.agrees, isTrue);
      expect(r.line, 'Will be saved as PKR 74.5');
    });
  });

  group('the count box (travellers)', () {
    const rows = <(String, bool, String)>[
      ('2', true, 'Will be saved as 2'),
      ('', true, 'Will be saved as 0'),
      ('2 adults', false,
          'This box would save 0 for "2 adults". Type figures only, for '
              'example 2.'),
      ('1.5', false,
          'This box would save 0 for "1.5". Type a whole number.'),
      ('1,000', false,
          'This box would save 0 for "1,000". Type it as 1000.'),
      ('Rs 2', false,
          'This box would save 0 for "Rs 2". Type figures only, for '
              'example 2.'),
    ];
    for (final (typed, agrees, line) in rows) {
      test('"$typed"', () {
        final r = count(typed);
        expect(r.agrees, agrees);
        expect(r.line, line);
      });
    }
  });

  group('the widgets', () {
    Widget host(Widget child) => MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)));

    testWidgets('CheckedNumberField reads back as you type, nothing more',
        (t) async {
      final c = TextEditingController(text: '0');
      await t.pumpWidget(host(CheckedNumberField(
        box: NumberBox('Refund', c,
            screenParse: today, zeroNote: ': no refund owed'),
        decoration: const InputDecoration(
            labelText: 'Refund owed to the customer (PKR)', isDense: true),
      )));
      expect(find.text('Refund owed to the customer (PKR)'), findsOneWidget);
      expect(find.text('Will be saved as Rs 0: no refund owed'),
          findsOneWidget);
      await t.enterText(find.byType(TextField), '25,000');
      await t.pump();
      expect(
          find.text('This box would save Rs 0 for "25,000". Type it as '
              '25000.'),
          findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      // Nothing is reformatted while typing (BF-18 open).
      expect(c.text, '25,000');
      await t.enterText(find.byType(TextField), '25000');
      await t.pump();
      expect(find.text('Will be saved as Rs 25,000'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);
    });

    testWidgets('NumberReadBack names the box that stops, once', (t) async {
      final pax = TextEditingController(text: '2');
      final sell = TextEditingController(text: '45,000');
      final boxes = [
        NumberBox('Travellers', pax,
            screenParse: today, kind: NumberKind.count),
        NumberBox('Selling', sell, screenParse: today),
      ];
      await t.pumpWidget(host(NumberReadBack(boxes)));
      expect(find.text('Will be saved as: travellers 2'), findsOneWidget);
      expect(
          find.text('Selling: This box would save Rs 0 for "45,000". Type '
              'it as 45000.'),
          findsOneWidget);
      expect(numbersAgree(boxes), isFalse);
      sell.text = '45000';
      await t.pump();
      expect(find.text('Will be saved as: travellers 2, selling Rs 45,000'),
          findsOneWidget);
      expect(find.textContaining('This box would save'), findsNothing);
      expect(numbersAgree(boxes), isTrue);
    });
  });

  test('the problem line names no number and points at the box', () {
    expect(kNumberStopProblem, 'Not saved: check the numbers marked above.');
  });
}
