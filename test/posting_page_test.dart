// The Posting Center's page (round 2 of the new import): what is pressed
// while another answer is awaited, what a clerk sees of the list on a
// laptop and on a phone, and what the ticks, the row buttons and the
// questions say.
//
// Every name, passport and account here is made up.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show PickedTravellerFile;

import 'support/fake_posting_server.dart';
import 'support/posting_desk.dart';

const _d = '2027-01-10', _r = '2027-01-25';
const _desk = Size(1920, 1080);

PickedTravellerFile _visas() => (
      name: 'visas.csv',
      bytes: Uint8List.fromList(utf8.encode(
          'Passenger name,Passport number,Visa type\n'
          'Test Traveller Eight,ZZ0000008,Umrah\n'
          'Test Traveller Nine,ZZ0000009,Umrah\n')),
    );

/// One posted, two not, and a stay in the other service.
List<PostingRow> _day() => [
      visaRow('1', 'Test Traveller One', dates: (_d, _r)),
      visaRow('2', 'Test Traveller Two', invoice: '', dates: (_d, _r)),
      visaRow('3', 'Test Traveller Three', invoice: '', dates: (_d, _r)),
      hotelRow('4', 'Test Guest Four', sale: 120000, agent: 'AG1'),
    ];

extension on PostingDesk {
  /// Presses [k] and does not wait for the answer.
  Future<void> press1(String k) async {
    // Whatever turns while it waits never settles.
    await t.ensureVisible(key(k).last);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(key(k).last, warnIfMissed: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  /// The answer is there now.
  Future<void> answer(Completer<void> hold) async {
    hold.complete();
    await t.pumpAndSettle();
  }

  bool chosen(String service) =>
      t.widget<ChoiceChip>(key('posting-service-$service')).selected;
  bool on(String k) => switch (t.widget(key(k).last)) {
        final IconButton b => b.onPressed != null,
        final ButtonStyleButton b => b.onPressed != null,
        final ChoiceChip b => b.onSelected != null,
        final w => throw 'no button: $w',
      };

  /// What the bar at the foot says, '' for nothing.
  String get said => find.byType(SnackBar).evaluate().isEmpty
      ? ''
      : t
          .widgetList<Text>(find.descendant(
              of: find.byType(SnackBar), matching: find.byType(Text)))
          .map((w) => w.data)
          .join(' ');
}

void main() {
  group('while an answer is awaited', () {
    testWidgets('a visa sheet is stored under Visa: another service cannot be '
        'opened before the check is there', (t) async {
      final hold = Completer<void>();
      final desk = await PostingDesk.open(t, _day(),
          size: _desk, visas: true, file: () async => _visas());
      desk.server.holdImport = hold;
      await desk.press1('posting-import');
      expect(desk.on('posting-service-hotel'), isFalse);
      await desk.press1('posting-service-hotel');
      expect(desk.chosen('visa'), isTrue);
      await desk.answer(hold);
      await desk.tap('posting-preview-import');
      expect(desk.server.sheets, [
        (service: 'visa', source: 'visas.csv', stored: false),
        (service: 'visa', source: 'visas.csv', stored: true),
      ]);
      expect(desk.on('posting-service-hotel'), isTrue);
    });

    testWidgets('a sheet goes where Import was pressed, also when another '
        'service was opened while the file was chosen; that page stays as it '
        'is', (t) async {
      final chosen = Completer<PickedTravellerFile?>();
      final desk = await PostingDesk.open(t, _day(),
          size: _desk, visas: true, file: () => chosen.future);
      await desk.press1('posting-import');
      await desk.tap('posting-service-hotel');
      await desk.press('Test Guest Four');
      expect(desk.say('posting-picked'), startsWith('1 ticked'));
      chosen.complete(_visas());
      await t.pumpAndSettle();
      await desk.tap('posting-preview-import');
      expect({for (final s in desk.server.sheets) s.service}, {'visa'});
      expect(desk.said, startsWith('Visa: 2 imported'));
      expect(desk.chosen('hotel'), isTrue);
      expect(desk.say('posting-picked'), startsWith('1 ticked'));
    });

    testWidgets('Review shows the rows of the service it was pressed for',
        (t) async {
      final desk = await PostingDesk.open(t, _day(),
          size: _desk,
          visas: true,
          before: (s) => s.manual['visa'] = const [
                StuckRow(id: '1', name: 'Test Traveller One', passport: '',
                    agentName: 'Test Agent One', amountPkr: 45000,
                    invoice: 'MF-INV-1', paidPkr: 0, reason: 'Two lines.'),
              ]);
      final hold = desk.server.holdStuck['visa'] = Completer<void>();
      await desk.press1('posting-sync-alert-check');
      await desk.press1('posting-service-hotel');
      expect(desk.chosen('visa'), isTrue);
      await desk.answer(hold);
      expect(t.takeException(), isNull);
      expect(desk.say('manual-check-count'), '1 Visa row to check');
    });

    testWidgets('the row buttons wait too, so nothing that was confirmed is '
        'dropped; a row can be ticked', (t) async {
      final desk = await PostingDesk.open(t, _day(), size: _desk, visas: true);
      final all = [
        'posting-view-1', 'posting-pay-1', 'posting-reverse-1',
        'posting-view-2', 'posting-edit-2', 'posting-delete-2',
      ];
      await desk.tap('posting-view-all');
      for (final k in all) {
        expect(desk.on(k), isTrue, reason: k);
      }
      final hold = desk.server.holdStuck['visa'] = Completer<void>();
      await desk.press1('posting-stuck-rows');
      for (final k in all) {
        expect(desk.on(k), isFalse, reason: k);
      }
      await desk.press1('posting-reverse-1');
      await desk.press1('posting-row-1');
      expect(find.byType(AlertDialog), findsNothing);
      await desk.press1('posting-row-2');
      expect(desk.say('posting-picked'), startsWith('1 ticked'));
      await desk.answer(hold);
      for (final k in all) {
        expect(desk.on(k), isTrue, reason: k);
      }
    });

    testWidgets('Ctrl+Enter does not open a Post window that could not send, '
        'and says so', (t) async {
      final desk = await PostingDesk.open(t, _day(), size: _desk, visas: true);
      await desk.tap('posting-row-2');
      final hold = desk.server.holdStuck['visa'] = Completer<void>();
      await desk.press1('posting-stuck-rows');
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pump(const Duration(milliseconds: 300));
      expect(desk.has('post-confirm'), isFalse);
      expect(desk.said, startsWith('Not done: another answer is still on its '
          'way.'));
      await desk.answer(hold);
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
      expect(desk.has('post-confirm'), isTrue);
    });

    testWidgets('on the full-screen list as well', (t) async {
      final desk = await PostingDesk.open(t, _day(), size: _desk, visas: true);
      await desk.tap('posting-view-more');
      await desk.tap('posting-row-2');
      await desk.tap('posting-full-agent');
      await desk.press('Test Agent Two');
      expect(desk.say('posting-full-picked'), startsWith('1 selected'));
      final hold = desk.server.holdWork = Completer<void>();
      await desk.press1('posting-full-allocate');
      for (final k in [
        'posting-full-allocate', 'posting-full-post', 'posting-full-costing',
        'posting-view-2', 'posting-edit-2',
      ]) {
        expect(desk.on(k), isFalse, reason: k);
      }
      await desk.answer(hold);
      expect(desk.server.calls.where((c) => c.startsWith('allocate')),
          ['allocate 2 AG2']);
      expect(desk.on('posting-full-allocate'), isTrue);
      expect(desk.on('posting-view-2'), isTrue);
    });
  });
}
