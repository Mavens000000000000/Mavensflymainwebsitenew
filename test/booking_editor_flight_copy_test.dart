// "Copy flight number" in the service editor (design 5.11.4), and the
// booking page's other writers (4.2, 9.y Y49).
//
// A transfer's Flight number field offers the flight numbers already on
// the booking's own air tickets. What it offers is a pure function, so
// it is tested here without the editor; that the editor passes it, draws
// the button and fills the field with the number (not its label) is read
// from the source, as the R14 pins are (the editor is reached only
// through the booking page, which needs the database).
//
// The page's cancel, task, status and refund calls stay as they were;
// what changed under them (3.9.5) is that a change made meanwhile is
// refused in plain words, which reach the page's red bar through
// runGuarded. The costing panel's add and remove are read from the
// source too: each hands the repository the cost typed or pressed.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_detail.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';

BookingComponent _line(String id, String kind,
        [Map<String, dynamic> fields = const {}]) =>
    BookingComponent(id: id, kind: kind, fields: fields);

ConfirmedBooking _booking(List<BookingComponent> lines) =>
    ConfirmedBooking(number: 'MF-BKG-261208-123450', components: lines);

void main() {
  group('flightNumberChoices', () {
    test('none: no line, no air ticket, or air tickets with no number', () {
      expect(flightNumberChoices(_booking(const [])), isEmpty);
      expect(
          flightNumberChoices(_booking([
            _line('c1', 'hotel', {'hotelName': 'Swissotel Al Maqam Makkah'}),
            // A transfer's own flight number is what the button fills,
            // never a source.
            _line('c2', 'transport', {'flightNo': 'SV 9739'}),
            _line('c3', 'flight', {'airline': 'Saudia'}),
            _line('c4', 'flight', {'flightNo': '   ', 'returnFlightNo': ''}),
            _line('c5', 'groupTicket', {'flightNo': null}),
          ])),
          isEmpty);
    });

    test('outbound only', () {
      final got = flightNumberChoices(_booking([
        _line('c1', 'transport'),
        _line('c2', 'flight', {'flightNo': 'SV 9739'}),
      ]));
      expect(got, [
        (label: 'SV 9739 · outbound · Air ticket c2', value: 'SV 9739'),
      ]);
    });

    test('outbound and return, in that order, trimmed', () {
      final got = flightNumberChoices(_booking([
        _line('c1', 'flight',
            {'flightNo': ' PK 741 ', 'returnFlightNo': 'PK 742'}),
      ]));
      expect(got, [
        (label: 'PK 741 · outbound · Air ticket c1', value: 'PK 741'),
        (label: 'PK 742 · return · Air ticket c1', value: 'PK 742'),
      ]);
    });

    test('two flights, a ticket and a group ticket, in line order', () {
      final got = flightNumberChoices(_booking([
        _line('c1', 'groupTicket',
            {'flightNo': 'SV 727', 'returnFlightNo': 'SV 726'}),
        _line('c2', 'hotel'),
        _line('c3', 'flight', {'returnFlightNo': 'EK 622'}),
      ]));
      expect(got, [
        (label: 'SV 727 · outbound · Air ticket c1', value: 'SV 727'),
        (label: 'SV 726 · return · Air ticket c1', value: 'SV 726'),
        (label: 'EK 622 · return · Air ticket c3', value: 'EK 622'),
      ]);
    });

    test('duplicates by value are removed, the first kept', () {
      final got = flightNumberChoices(_booking([
        _line('c1', 'flight',
            {'flightNo': 'SV 9739', 'returnFlightNo': 'SV 9740'}),
        // The same group on a second ticket line, one number with
        // spaces around it.
        _line('c2', 'groupTicket',
            {'flightNo': ' SV 9739', 'returnFlightNo': 'SV 9740 '}),
        // A return equal to the outbound is offered once.
        _line('c3', 'flight', {'flightNo': 'XY 1', 'returnFlightNo': 'XY 1'}),
      ]));
      expect(got, [
        (label: 'SV 9739 · outbound · Air ticket c1', value: 'SV 9739'),
        (label: 'SV 9740 · return · Air ticket c1', value: 'SV 9740'),
        (label: 'XY 1 · outbound · Air ticket c3', value: 'XY 1'),
      ]);
    });
  });

  group('the editor (read from the source)', () {
    final editor =
        File('lib/features/admin/booking_detail.dart').readAsStringSync();

    test('the service editor is handed the choices and draws the button',
        () {
      expect(editor, contains('flightNumbers: flightNumberChoices(b),'));
      expect(editor, contains("label: const Text('Copy flight number')"));
      expect(editor, contains('Icons.content_copy_outlined, size: 15'));
      // Only under a transfer's Flight number field, only when there is
      // something to copy.
      expect(editor, contains("_kind != 'transport' ||"));
      expect(editor, contains("f.key != 'flightNo' ||"));
      expect(editor, contains('widget.flightNumbers.isEmpty'));
      // Several choices: a menu at the button.
      expect(editor, contains('showMenu<String>('));
    });

    test('the copy\'s source puts the number itself, never its label, in '
        'the Flight number field', () {
      // Read, not run: the editor is reached only through the booking
      // page, which needs the database, so a button that did nothing
      // with these lines still in place would pass here too. What the
      // lines say: the button fills its own field, and only when there is
      // something to copy. One choice goes in at once; from the menu, the
      // one picked. Either way the field gets the value ('SV 9739'),
      // never the label ('SV 9739 · outbound · Air ticket c2') that the
      // menu shows.
      expect(editor, contains('_copyFlightNumber(button, _fields[f.key])'));
      expect(editor, contains('if (field == null || choices.isEmpty) return;'));
      expect(editor, contains('field.text = choices.single.value;'));
      expect(
          editor,
          contains(
              'PopupMenuItem<String>(value: c.value, child: Text(c.label))'));
      expect(editor, contains('field.text = value;'));
    });

    test('the R14 pins are still present', () {
      // test/booking_transfer_clock_test.dart, "both editors hand their
      // own date rows to the rule": the pin itself, and what it pins.
      final pins =
          File('test/booking_transfer_clock_test.dart').readAsStringSync();
      expect(pins, contains('both editors hand their own date rows to the '
          'rule'));
      for (final piece in [
        'serviceDatesToStore(',
        'opened: _opened,',
        'start: _start,',
        'end: _end,',
        'startAt: dates.startAt,',
        'endAt: dates.endAt,',
        'fields: dates.fields,',
      ]) {
        expect(pins, contains("'$piece'"), reason: piece);
        expect(editor, contains(piece), reason: piece);
      }
      expect(pins, contains("contains('fields: withPickedClock(')"));
      expect(
          File('lib/features/admin/booking_quick_add.dart').readAsStringSync(),
          contains('fields: withPickedClock('));
    });
  });

  group('the booking page\'s other writers', () {
    final page =
        File('lib/features/admin/booking_detail.dart').readAsStringSync();

    test('keep their calls, each inside runGuarded', () {
      for (final call in [
        '() => repo.setStage(b, s),',
        'runGuarded(context, () => repo.markRefundPaid(b),',
        '() => repo.setTask(b, t.code, state,',
        '() => repo.cancel(',
      ]) {
        expect(page, contains(call), reason: call);
      }
    });

    test('the costing panel adds and removes the cost it was given', () {
      // 3.9.5, C12: the cost typed in the dialog is the one added, and
      // the cost whose bin was pressed is the one removed, each on the
      // fresh booking and inside runGuarded.
      final costing =
          File('lib/features/admin/booking_costing.dart').readAsStringSync();
      expect(costing, contains('final line = await showDialog<CostLine>('));
      expect(
          costing,
          contains(
              'await ref.read(bookingCostsApiProvider).addOther(b.number, line);'));
      expect(costing, contains('final line = b.otherCosts[index];'));
      expect(
          costing,
          contains('await ref.read(bookingCostsApiProvider)'
              '.removeOther(b.number, line);'));
      expect(costing, isNot(contains('BookingRepo(')));
    });

    const cancelledBy = 'ops.editor@example.test';
    final cancelled = ConfirmedBooking(
      number: 'MF-BKG-261208-123450',
      stage: BookingStage.cancelled,
      cancellation: BookingCancellation(
        at: DateTime.utc(2026, 12, 8, 11, 20),
        by: cancelledBy,
        reason: 'Customer changed plans',
      ),
    );

    String refusal(FreshChange c) => switch (c) {
          FreshRefused(:final message) => message,
          FreshNext() => fail('expected a refusal'),
        };

    test('a change made meanwhile is refused in plain words', () {
      final again = BookingCancellation(
          at: DateTime.utc(2026, 12, 9), by: 'sales@example.test',
          reason: 'Duplicate');
      expect(
          refusal(withCancellation(cancelled, again)),
          'This booking was already cancelled by ops.editor on 8 Dec. '
          'Nothing was saved.');
      // A cancel with no date leaves the "on" part out.
      final undated = ConfirmedBooking(
        number: 'MF-BKG-261208-123450',
        stage: BookingStage.cancelled,
        cancellation: const BookingCancellation(by: cancelledBy),
      );
      expect(refusal(withCancellation(undated, again)),
          'This booking was already cancelled by ops.editor. '
          'Nothing was saved.');
      expect(refusal(withStage(cancelled, BookingStage.confirmed)),
          'This booking was cancelled meanwhile. Nothing was saved.');
      expect(
          refusal(withTaskState(cancelled, 'confirm', TaskState.done,
              by: 'sales@example.test', now: DateTime.utc(2026, 12, 9))),
          'This task is no longer on the booking. Nothing was saved.');
      expect(refusal(withRefundPaid(cancelled, DateTime.utc(2026, 12, 9))),
          'The refund is already marked paid. Nothing was saved.');
    });

    testWidgets('and the refusal reaches the red bar as written', (t) async {
      final message = refusal(withCancellation(
          cancelled,
          BookingCancellation(
              at: DateTime.utc(2026, 12, 9), by: 'sales@example.test')));
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => runGuarded(
                  context, () async => throw BookingSaveRefused(message)),
              child: const Text('Cancel booking'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('Cancel booking'));
      await t.pump();
      expect(
          find.text('Failed: This booking was already cancelled by '
              'ops.editor on 8 Dec. Nothing was saved.'),
          findsOneWidget);
    });
  });
}
