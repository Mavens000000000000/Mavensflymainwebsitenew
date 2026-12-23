// The Posting Center's page (round 2 of the new import): what is pressed
// while another answer is awaited, what a clerk sees of the list on a
// laptop and on a phone, and what the ticks, the row buttons and the
// questions say. Where it counts what is in sight, the menu, the top bar
// and the tabs of the Posting Center stand round it as in the console.
//
// Every name, passport and account here is made up.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart' show cc;
import 'package:mavensfly/data/models/cms_models.dart' show InvoiceDoc;
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart'
    show InvoiceCostsDialog;
import 'package:mavensfly/features/admin/transaction_panel.dart'
    show TransactionDialog;
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show PickedTravellerFile;
import 'package:mavensfly/features/admin/widgets/console_components.dart'
    show StatusChip;
import 'package:mavensfly/features/admin/widgets/missing_travel_dates_alert.dart'
    show MissingTravelDatesBadge;

import 'support/fake_import_server.dart';
import 'support/fake_posting_server.dart';
import 'support/mem_firestore_costs.dart';
import 'support/posting_desk.dart';
import 'support/posting_frame.dart';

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

/// The day staff open the page on: both notices are there.
FakePostingServer _ordinary({int more = 6}) {
  final s = FakePostingServer({for (final r in ordinaryDay(more: more)) r.id: r})
    ..batches = const [
      PostingBatch('visas.xlsx', 'Test Visa Desk', '2026-12-20T08:00:00Z',
          12, 12, 0, 0),
    ]
    ..reversals = const [
      PostingReversal('MF-INV-4', 'Test Agent One', 1, 45000, 'Test Accounts',
          '2026-12-21T10:00:00Z', 'Wrong agent.'),
    ];
  ordinaryChecks(s);
  return s;
}

extension on Desk {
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
  late MemStore store;
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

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
      // It stands with another account: moved on a yes.
      await t.tap(find.text('Move'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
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

  group('the list is the page', () {
    // The window of a laptop is what its browser leaves of the screen.
    for (final (size, rows) in const [
      (Size(1366, 650), 5), (Size(1366, 768), 6), (Size(1280, 720), 6),
      (Size(1536, 730), 6), (Size(1920, 969), 8), (Size(390, 664), 1),
      (Size(360, 740), 2),
    ]) {
      final at = '${size.width.toInt()} x ${size.height.toInt()}';
      testWidgets('$at: $rows rows in sight on an ordinary day, with both '
          'notices, the ticks and the button that posts', (t) async {
        final p = await PostingFrame.open(t, size: size, server: _ordinary());
        expect(t.takeException(), isNull);
        expect(p.wholeRows, greaterThanOrEqualTo(rows));
        for (final k in [
          'posting-missing-dates-alert', 'posting-sync-alert',
          'posting-search', 'posting-import', 'posting-picked', 'posting-post',
        ]) {
          expect(p.sees(k), isTrue, reason: k);
        }
      });
    }

    testWidgets('a service desk, which has no tabs, sees as much, and so does '
        'the CEO with his two buttons more', (t) async {
      final p = await PostingFrame.open(t,
          desk: true, server: _ordinary()..canPost = false);
      expect(p.wholeRows, greaterThanOrEqualTo(5));
      expect(p.sees('posting-allocate'), isTrue);
      await t.pumpWidget(const SizedBox());
      final ceo = await PostingFrame.open(t,
          server: _ordinary()..canDelete = true..canFullImport = true);
      expect(ceo.wholeRows, greaterThanOrEqualTo(5));
      expect(ceo.sees('posting-full-import'), isTrue);
      expect(ceo.sees('posting-delete-picked'), isTrue);
    });

    for (final size in const [Size(1366, 650), Size(390, 664)]) {
      testWidgets('${size.width.toInt()} wide: the last of 60 rows is reached, '
          'and the ticks and the button that posts never scroll away',
          (t) async {
        final p = await PostingFrame.open(t,
            size: size, server: _ordinary(more: 54));
        final list = Offset(size.width - 60, size.height - 90);
        for (var i = 0; i < 40; i++) {
          await t.dragFrom(list, const Offset(0, -200));
          await t.pumpAndSettle();
        }
        expect(p.has('posting-row-61'), isTrue);
        final last = t.getRect(p.key('posting-row-61'));
        final bar = t.getRect(p.key('posting-bar'));
        expect(last.bottom, lessThanOrEqualTo(bar.top + 0.5));
        expect(p.sees('posting-post') && p.sees('posting-picked'), isTrue);
        // On a phone the list has the page to itself by then.
        if (p.phone) expect(p.wholeRows, greaterThanOrEqualTo(9));
        await p.tick('posting-row-61');
        expect(p.say('posting-picked'), '1 ticked · PKR 45,000');
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a folded notice says its number and opens with a press: '
        'every word of it is there, and its buttons work folded too',
        (t) async {
      final p = await PostingFrame.open(t, server: _ordinary());
      String all(String k) => p.words(k).join(' ');
      expect(all('posting-missing-dates-alert'),
          contains('2 posted visas have NO TRAVEL DATES'));
      expect(all('posting-sync-alert'),
          contains('1 came back · 1 to check · 1 for Accounts'));
      await p.tap('posting-sync-alert-view');
      expect(p.has('returned-count'), isTrue);
      await p.press('Done');
      await p.tap('posting-missing-dates-open');
      expect(p.has('missing-dates-search'), isTrue);
      await p.press('Done');
      await p.tap('posting-missing-dates-alert');
      await p.tap('posting-sync-alert');
      expect(all('posting-missing-dates-alert'), contains('— click a '
          'traveller and add the dates in Edit.'));
      expect(all('posting-sync-alert'), allOf(
          contains('1 Visa row taken off an invoice or agent account came '
              'back Unposted by itself — ready to post to the right account.'),
          contains('1 Visa row needs a manual check — nothing is changed for '
              'it until a person checks.'),
          contains('1 Visa row needs Accounts: the vendor bill is paid or in '
              'a closed month.')));
      await p.tap('posting-sync-alert');
      expect(all('posting-sync-alert'), isNot(contains('manual check')));
    });

    testWidgets('a big window shows the notices whole from the start, and '
        'everything else without a press', (t) async {
      final p = await PostingFrame.open(t,
          size: const Size(1920, 1000), server: _ordinary());
      expect(p.words('posting-sync-alert').join(' '),
          contains('until a person checks'));
      for (final k in [
        'unposted-total', 'posting-view-paid', 'posting-view-more',
        'posting-download', 'posting-stuck-rows', 'posting-reversals',
        'posting-history-open', 'posting-step-help',
      ]) {
        expect(p.sees(k), isTrue, reason: k);
      }
    });

    testWidgets('on a laptop what folds stands behind "More", and the four '
        'other views in the menu behind the steps', (t) async {
      final p = await PostingFrame.open(t, server: _ordinary());
      const folded = [
        'unposted-total', 'posting-download', 'posting-stuck-rows',
        'posting-reversals', 'posting-history-open', 'posting-step-help',
      ];
      for (final k in folded) {
        expect(p.has(k), isFalse, reason: k);
      }
      await p.tap('posting-more');
      for (final k in folded) {
        expect(p.has(k), isTrue, reason: k);
      }
      await p.tap('posting-more');
      for (final (view, name) in const [
        ('allocated', 'Allocated 8'), ('pending', 'Payment pending 3'),
        ('paid', 'Fully paid 0'), ('unposted', 'Unposted entries 9'),
      ]) {
        await p.tap('posting-more-views');
        await p.tap('posting-view-$view');
        expect(p.words('posting-more-views'), [name]);
      }
    });

    testWidgets('on a phone "More" holds the rest, and a press on the ticks '
        'the buttons beside Post; the CEO has his full import in sight, and '
        'a whole row under it', (t) async {
      final p = await PostingFrame.open(t,
          size: const Size(390, 664),
          server: _ordinary()..canDelete = true..canFullImport = true);
      expect(p.sees('posting-full-import'), isTrue);
      expect(p.wholeRows, greaterThanOrEqualTo(1));
      await p.tap('posting-more');
      for (final k in [
        'unposted-total', 'posting-view-more', 'posting-download',
        'posting-stuck-rows', 'posting-reversals', 'posting-history-open',
        'posting-step-help',
      ]) {
        await p.see(k);
        expect(p.sees(k), isTrue, reason: k);
      }
      expect(p.has('posting-allocate'), isFalse);
      await p.tap('posting-bar-more');
      for (final k in [
        'posting-agent', 'posting-allocate', 'posting-reject',
        'posting-delete-picked', 'posting-post', 'posting-picked',
      ]) {
        expect(p.sees(k), isTrue, reason: k);
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('on a phone the account whose rows are shown is chosen by the '
        'button beside the search, and then stands under it', (t) async {
      final p = await PostingFrame.open(t,
          size: const Size(390, 664), server: _ordinary());
      expect(find.text('All accounts'), findsNothing);
      await p.choose('posting-agent-filter', 'Test Agent Two');
      expect(p.words('posting-agent-filter'), contains('Test Agent Two'));
      expect(p.has('posting-row-6') && !p.has('posting-row-7'), isTrue);
      await p.choose('posting-agent-filter', 'All accounts');
      expect(p.has('posting-row-7'), isTrue);
    });

    testWidgets('what was done is said over the bar: the next button can be '
        'pressed at once', (t) async {
      for (final size in const [Size(1366, 650), Size(390, 664)]) {
        final p = await PostingFrame.open(t, size: size, server: _ordinary());
        await p.tick('posting-row-5');
        if (p.phone) await p.tap('posting-bar-more');
        await p.choose('posting-agent', 'Test Agent Two');
        await p.tap('posting-allocate');
        final said = find.descendant(
            of: find.byType(SnackBar), matching: find.byType(Material));
        expect(said, findsWidgets);
        expect(t.getRect(said.first).bottom,
            lessThanOrEqualTo(t.getRect(p.key('posting-bar')).top));
        expect(p.sees('posting-post') && p.sees('posting-picked'), isTrue);
        await t.pumpWidget(const SizedBox());
      }
    });
  });

  group('a look at the other tab of the Posting Center', () {
    // Two hotel rows ticked, under Not allocated, with "Guest" searched.
    Future<PostingFrame> working(WidgetTester t) async {
      final p = await PostingFrame.open(t,
          server: _ordinary()
            ..rows.addAll({
              for (final r in [
                hotelRow('41', 'Test Guest One', sale: 120000),
                hotelRow('42', 'Test Guest Two', sale: 80000),
                hotelRow('43', 'Test Guest Three', sale: 60000),
              ]) r.id: r,
            }));
      await p.tap('posting-service-hotel');
      await p.tap('posting-view-unallocated');
      await p.text('posting-search', 'Guest T');
      await p.tick('posting-row-42');
      await p.tick('posting-row-43');
      expect(p.say('posting-picked'), '2 ticked · PKR 140,000');
      return p;
    }

    testWidgets('loses nothing: the service, the view, the search and the '
        'ticks stay, and the list is read again without a word', (t) async {
      final p = await working(t);
      final read = p.server.boards;
      await p.tap('posting-tab-single');
      expect(p.has('posting-picked'), isFalse);
      // Somebody else corrects a rate meanwhile.
      p.server.rows['42'] = hotelRow('42', 'Test Guest Two', sale: 90000);
      final hold = p.server.holdBoard = Completer<void>();
      await t.tap(p.key('posting-tab-bulk'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      // What was on show stands there while the list is read.
      expect(t.widget<ChoiceChip>(p.key('posting-service-hotel')).selected,
          isTrue);
      expect(p.say('posting-picked'), '2 ticked · PKR 140,000');
      hold.complete();
      await t.pumpAndSettle();
      expect(p.server.boards, read + 1);
      expect(p.say('posting-picked'), '2 ticked · PKR 150,000');
      expect(p.say('posting-step-title'), startsWith('Step 3'));
      expect(p.box('posting-search'), 'Guest T');
      expect(p.has('posting-row-41'), isFalse);
      expect(p.has('posting-row-42'), isTrue);
    });

    testWidgets('and its keys do nothing here meanwhile', (t) async {
      final p = await working(t);
      await p.tap('posting-tab-single');
      FocusManager.instance.primaryFocus?.unfocus();
      Future<void> ctrl(LogicalKeyboardKey k) async {
        await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await t.sendKeyEvent(k);
        await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await t.pumpAndSettle();
      }

      await ctrl(LogicalKeyboardKey.enter);
      expect(p.has('post-confirm'), isFalse);
      await ctrl(LogicalKeyboardKey.keyA);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await p.tap('posting-tab-bulk');
      expect(p.say('posting-picked'), '2 ticked · PKR 140,000');
      // Here they work.
      FocusManager.instance.primaryFocus?.unfocus();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(p.say('posting-picked'), '0 ticked · PKR 0');
    });
  });

  group('the ticks', () {
    // Eight that wait for an account, and two more.
    Future<PostingFrame> open(WidgetTester t,
            {Size size = const Size(1366, 768)}) =>
        PostingFrame.open(t,
            size: size,
            server: FakePostingServer({
              for (var i = 1; i <= 10; i++)
                '$i': visaRow('$i', 'Test Traveller $i', back: true,
                    dates: (_d, _r)),
            }));
    Future<void> allocate(PostingFrame p, String to) async {
      if (p.phone && !p.has('posting-agent')) await p.tap('posting-bar-more');
      await p.choose('posting-agent', to);
      await p.tap('posting-allocate');
    }

    testWidgets('the bar says how many ticked rows are not in this view',
        (t) async {
      for (final size in const [Size(1366, 768), Size(390, 664)]) {
        final p = await open(t, size: size);
        await p.tick('posting-row-1');
        await p.tick('posting-row-2');
        expect(p.say('posting-picked'), '2 ticked · PKR 90,000');
        expect(p.has('posting-picked-away'), isFalse);
        await p.text('posting-search', 'Traveller 2');
        expect(p.say('posting-picked'), '2 ticked · PKR 90,000');
        expect(p.say('posting-picked-away'), '1 not in this view');
        expect(p.sees('posting-picked-away'), isTrue);
        await p.text('posting-search', '');
        expect(p.has('posting-picked-away'), isFalse);
        await p.tap('posting-view-failed');
        expect(p.say('posting-picked-away'), '2 not in this view');
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('and the full-screen list says it too', (t) async {
      final p = await open(t);
      await p.tick('posting-row-1');
      await p.tap('posting-view-more');
      expect(p.has('posting-full-picked-away'), isFalse);
      await p.text('posting-full-search', 'Traveller 2');
      expect(p.say('posting-full-picked'), '1 selected · PKR 45,000');
      expect(p.say('posting-full-picked-away'), '1 not in this view');
    });

    testWidgets('go with the rows that Allocate takes out of the view: the '
        'next Allocate does not move them to another agency', (t) async {
      final p = await open(t);
      await p.tap('posting-view-unallocated');
      for (var i = 1; i <= 8; i++) {
        await p.see('posting-row-$i');
        await p.tick('posting-row-$i');
      }
      await allocate(p, 'Test Agent One');
      expect(p.say('posting-picked'), '0 ticked · PKR 0');
      await p.tick('posting-row-9');
      await p.tick('posting-row-10');
      await allocate(p, 'Test Agent Two');
      expect(p.server.calls.where((c) => c.startsWith('allocate')),
          ['allocate 1,2,3,4,5,6,7,8 AG1', 'allocate 9,10 AG2']);
      int with_(String agent) =>
          p.server.rows.values.where((r) => r.agentId == agent).length;
      expect((with_('AG1'), with_('AG2')), (8, 2));
    });

    testWidgets('stay on rows that are still on show, for the posting; a row '
        'of another account moves only on a yes', (t) async {
      final p = await open(t);
      await p.tick('posting-row-1');
      await allocate(p, 'Test Agent One');
      expect(p.say('posting-picked'), startsWith('1 ticked'));
      await p.tick('posting-row-2');
      await allocate(p, 'Test Agent Two');
      expect(find.text('Move it to another account?'), findsOneWidget);
      expect(find.text('1 of the 2 ticked rows already stands with Test '
          'Agent One. Move it to Test Agent Two too?'), findsOneWidget);
      await p.press('Cancel');
      expect(p.server.rows['1']!.agentId, 'AG1');
      expect(p.server.rows['2']!.agentId, '');
      expect(p.say('posting-picked'), startsWith('2 ticked'));
      await p.tap('posting-allocate');
      await p.press('Move');
      expect(p.server.rows['1']!.agentId, 'AG2');
      expect(p.server.rows['2']!.agentId, 'AG2');
    });

    testWidgets('a row that somebody else posted meanwhile keeps none',
        (t) async {
      final p = await open(t);
      await p.tick('posting-row-1');
      await p.tick('posting-row-2');
      p.server.rows['1'] = visaRow('1', 'Test Traveller 1', dates: (_d, _r));
      await p.tap('posting-tab-single');
      await p.tap('posting-tab-bulk');
      expect(p.say('posting-picked'), '1 ticked · PKR 45,000');
    });
  });

  testWidgets('the CEO\'s Delete stays after a save, also while the list is '
      'read again or cannot be read', (t) async {
    final p = await PostingFrame.open(t, server: _ordinary()..canDelete = true);
    void deletes(String when) {
      expect(p.has('posting-delete-picked'), isTrue, reason: when);
      expect(t.widget<IconButton>(p.key('posting-delete-6')).tooltip,
          'Delete this row', reason: when);
    }

    deletes('at the start');
    final hold = p.server.holdBoard = Completer<void>();
    await p.tap('posting-view-6');
    await p.tap('posting-entry-edit');
    await p.text('posting-entry-name', 'Test Traveller Uno');
    await p.see('posting-entry-save-only');
    await t.tap(p.key('posting-entry-save-only'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(p.server.rows['6']!.text('name'), 'Test Traveller Uno');
    deletes('while the list is read');
    p.server
      ..holdBoard = null
      ..failBoard = 'No connection.';
    hold.complete();
    await t.pumpAndSettle();
    deletes('when the list could not be read');
    await p.tap('posting-view-more');
    expect(p.has('posting-full-delete'), isTrue);
    expect(t.widget<IconButton>(p.key('posting-delete-6').last).tooltip,
        'Delete this row');
  });

  group('a desk opens on its own service', () {
    FakePostingServer hotels() => FakePostingServer({
          '1': hotelRow('1', 'Test Guest One', sale: 120000),
        })
          ..canPost = false
          ..services = const ['hotel'];

    testWidgets('when Visa is not open to it, and only its own have a button',
        (t) async {
      final p = await PostingFrame.open(t, desk: true, server: hotels());
      expect(p.has('posting-error'), isFalse);
      expect(find.text('Test Guest One'), findsOneWidget);
      expect(t.widget<ChoiceChip>(p.key('posting-service-hotel')).selected,
          isTrue);
      expect(p.server.opened, ['visa', 'hotel']);
      expect(find.byType(ChoiceChip), findsOneWidget);
    });

    testWidgets('a server that does not name them yet: the reason and every '
        'button, as today', (t) async {
      final p = await PostingFrame.open(t,
          desk: true, server: hotels()..silent = true);
      expect(p.say('posting-error'), 'This service is not open to your login.');
      expect(find.byType(ChoiceChip), findsNWidgets(kPostingServices.length));
      await p.tap('posting-service-hotel');
      expect(find.text('Test Guest One'), findsOneWidget);
    });

    testWidgets('a login with no service at all is told so, and nothing is '
        'asked for over and over', (t) async {
      final p = await PostingFrame.open(t,
          desk: true, server: hotels()..services = const []);
      expect(p.say('posting-error'), 'This service is not open to your login.');
      expect(p.server.boards, 1);
    });
  });

  group('the window of a failed entry says why, at the top', () {
    const bad = 'Passport number "BAD" does not look like a passport number.';
    FakePostingServer day() => FakePostingServer({
          '1': visaRow('1', 'Test Traveller One', back: true,
              errors: const [bad, 'Visa type is missing.']),
          '2': visaRow('2', 'Test Traveller Two', invoice: '',
              postError: 'The month December 2026 is closed.'),
        });

    for (final size in const [Size(1366, 768), Size(390, 664)]) {
      testWidgets('${size.width.toInt()} wide, in the view and in Edit; a '
          'correction that leaves another fault says that one', (t) async {
        final p = await PostingFrame.open(t, size: size, server: day());
        await p.tap('posting-view-failed');
        await p.tap('posting-view-1');
        expect(p.words('posting-entry-failed'), [bad, 'Visa type is missing.']);
        // Before the badges and everything else.
        final why = t.getRect(p.key('posting-entry-failed'));
        expect(why.bottom, lessThan(t.getRect(find.text('TRAVELLER')).top));
        expect(why.bottom, lessThanOrEqualTo(
            t.getRect(find.byType(MissingTravelDatesBadge).last).top));
        await p.tap('posting-entry-edit');
        expect(p.words('posting-entry-failed').first, bad);
        expect(p.sees('posting-entry-failed'), isTrue);
        p.server.stillWrong = const ['Visa type is missing.'];
        await p.text('posting-entry-passportNumber', 'ZZ1000001');
        await p.tap('posting-entry-save');
        expect(p.words('posting-entry-failed'), ['Visa type is missing.']);
        p.server.stillWrong = const [];
        await p.text('posting-entry-visaType', 'Visit');
        await p.tap('posting-entry-save');
        expect(p.has('posting-entry-failed'), isFalse);
        expect(p.server.rows['1']!.failed, isFalse);
      });
    }

    testWidgets('and why its last posting did not go through', (t) async {
      final p = await PostingFrame.open(t, server: day());
      await p.tap('posting-view-2');
      expect(p.words('posting-entry-failed'),
          ['Not posted: The month December 2026 is closed.']);
    });

    testWidgets('one with nothing wrong has no such words', (t) async {
      final p = await PostingFrame.open(t, server: _ordinary());
      await p.tap('posting-view-6');
      expect(p.has('posting-entry-failed'), isFalse);
    });
  });

  group('on a laptop', () {
    /// [words] in the row [k] are drawn to their end.
    bool whole(PostingFrame p, String k, String words) {
      final f = find.descendant(of: p.key(k), matching: find.text(words));
      return !p.t
          .renderObject<RenderParagraph>(
              find.descendant(of: f, matching: find.byType(RichText)))
          .didExceedMaxLines;
    }

    for (final width in const [1280.0, 1366.0, 1536.0]) {
      final at = '${width.toInt()} wide';
      testWidgets('$at a name and a passport number are read whole, and the '
          'buttons of a row stand at the right edge, wherever the list is '
          'swiped to', (t) async {
        final p = await PostingFrame.open(t,
            size: Size(width, 720), server: _ordinary()..canDelete = true);
        void reached(String when) {
          for (final k in [
            'posting-view-7', 'posting-edit-7', 'posting-delete-7',
          ]) {
            expect(p.sees(k), isTrue, reason: '$k $when');
          }
          final right = t.getRect(p.key('posting-delete-7')).right;
          expect(right, closeTo(width - 16, 1), reason: when);
        }

        expect(whole(p, 'posting-row-7', 'Muhammad Abdullah Test Traveller Six'),
            isTrue);
        expect(whole(p, 'posting-row-10', 'ZZ00000010'), isTrue);
        for (final head in ['Passenger name', 'Passport number']) {
          expect(t.renderObject<RenderParagraph>(find.descendant(
              of: find.text(head), matching: find.byType(RichText)))
              .didExceedMaxLines, isFalse);
        }
        reached('at rest');
        final row = t.getRect(p.key('posting-row-7'));
        await t.dragFrom(Offset(700, row.center.dy), const Offset(-600, 0));
        await t.pumpAndSettle();
        reached('swiped to the end');
        // Nothing of the row is lost under them.
        expect(find.text('Posting reference').hitTestable(), findsOneWidget);
        await p.tap('posting-edit-7');
        expect(find.byType(Dialog).evaluate().isNotEmpty ||
            find.byType(AlertDialog).evaluate().isNotEmpty, isTrue);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a list with nothing posted in it keeps no room for the '
        'numbers of invoices: a hotel list is read whole', (t) async {
      final p = await PostingFrame.open(t, server: FakePostingServer({
        for (var i = 1; i < 6; i++)
          '$i': hotelRow('$i', 'Test Guest $i', agent: 'AG1', sale: 289520),
      }));
      await p.tap('posting-service-hotel');
      final eye = t.getRect(p.key('posting-view-1'));
      expect(t.getRect(find.text('Posting reference')).right,
          lessThanOrEqualTo(eye.left));
      expect(whole(p, 'posting-row-1', '289,520'), isTrue);
    });

    testWidgets('a posted row has its three there too, on the page and in the '
        'full-screen list', (t) async {
      final p = await PostingFrame.open(t, server: _ordinary());
      await p.tap('posting-view-posted');
      const all = ['posting-view-2', 'posting-pay-2', 'posting-reverse-2'];
      for (final k in all) {
        expect(p.sees(k), isTrue, reason: k);
      }
      await p.tap('posting-view-more');
      for (final k in all) {
        expect(p.sees(k), isTrue, reason: '$k, full screen');
      }
      await p.tap('posting-reverse-2');
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  group('Reverse says what goes and what stays', () {
    FakePostingServer day() => FakePostingServer({
          '1': visaRow('1', 'Test Traveller One', dates: (_d, _r),
              cost: 70000, bill: 'MF-INV-1-COST-1'),
          '2': visaRow('2', 'Test Traveller Two', dates: (_d, _r),
              cost: 50000, bill: 'MF-INV-1-COST-2'),
          '3': visaRow('3', 'Test Traveller Three', dates: (_d, _r),
              cost: 120000, vendor: 'V2', bill: 'MF-INV-1-COST-3'),
          '4': visaRow('4', 'Test Traveller Four', dates: (_d, _r),
              invoice: 'MF-INV-2'),
          '5': visaRow('5', 'Test Traveller Five', dates: (_d, _r),
              invoice: 'MF-INV-3', paid: 20000),
        });
    Future<PostingFrame> ask(WidgetTester t, String id,
        {List<InvoiceDoc> invoices = const []}) async {
      final p =
          await PostingFrame.open(t, server: day(), invoices: invoices);
      await p.tap('posting-view-posted');
      await p.tap('posting-reverse-$id');
      return p;
    }

    testWidgets('the vendor bills with their sums, the costs that stay, and '
        'no button before there is a reason', (t) async {
      final p = await ask(t, '1');
      expect(p.say('posting-reverse-summary'),
          startsWith('3 rows, PKR 135,000, Test Agent One.'));
      expect(p.say('posting-reverse-bills'),
          'Taken out with it: 3 vendor bills, PKR 240,000 (Test Vendor One '
          'PKR 120,000, Test Vendor Two PKR 120,000).');
      expect(p.say('posting-reverse-stays'), 'Not taken out: a cost entered '
          'on this invoice in Costs and vendors. It stays on the vendor\'s '
          'account. If it is not owed any more, take it out there first.');
      bool ready() => t
          .widget<FilledButton>(p.key('posting-reverse-confirm'))
          .enabled;
      const need = 'Write the reason (4 letters or more)';
      expect(ready(), isFalse);
      expect(find.text(need), findsOneWidget);
      await p.text('posting-reverse-reason', 'abc');
      expect(ready(), isFalse);
      await p.text('posting-reverse-reason', 'Wrong rate');
      expect(ready(), isTrue);
      expect(find.text(need), findsNothing);
      await p.tap('posting-reverse-confirm');
      expect(p.server.calls, contains('reverse MF-INV-1 Wrong rate'));
    });

    testWidgets('one vendor is named once, and where there is no bill none is '
        'spoken of', (t) async {
      final p = await ask(t, '4');
      expect(p.has('posting-reverse-bills'), isFalse);
      expect(p.has('posting-reverse-stays'), isTrue);
      await p.press('Cancel');
      p.server.rows['3'] = visaRow('3', 'Test Traveller Three',
          dates: (_d, _r), invoice: 'MF-INV-2', cost: 30000,
          bill: 'MF-INV-2-COST-1');
      await p.tap('posting-tab-single');
      await p.tap('posting-tab-bulk');
      await p.tap('posting-reverse-4');
      expect(p.say('posting-reverse-bills'),
          'Taken out with it: 1 vendor bill, PKR 30,000 (Test Vendor One).');
    });

    testWidgets('Costs and vendors of the invoice opens from there', (t) async {
      final p = await ask(t, '1');
      await p.tap('posting-reverse-costs');
      expect(find.text('Invoice MF-INV-1 was not found.'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      final q = await ask(t, '1', invoices: [
        InvoiceDoc.fromMap('made-in-invoices', const {
          'number': 'MF-INV-1', 'customerName': 'Test Agent One',
          'partyType': 'agent', 'items': [], 'totalPkr': 135000,
        }),
      ]);
      await q.tap('posting-reverse-costs');
      expect(find.byType(InvoiceCostsDialog), findsOneWidget);
    });

    testWidgets('a row whose invoice received money has the icon in grey, and '
        'the reason with it', (t) async {
      final p = await PostingFrame.open(t, server: day());
      await p.tap('posting-view-posted');
      final icon = t.widget<IconButton>(p.key('posting-reverse-5'));
      expect(icon.onPressed, isNull);
      expect(icon.tooltip, 'Money was received on this invoice: reverse the '
          'receipt first');
      expect(p.has('posting-reverse-1'), isTrue);
    });
  });

  group('a row that was added on its invoice', () {
    const via = 'Posted via invoice';
    FakePostingServer day() => FakePostingServer({
          '1': visaRow('1', 'Test Traveller One', dates: (_d, ''), ref: via),
          '2': visaRow('2', 'Test Traveller Two', dates: (_d, _r),
              invoice: 'MF-INV-2'),
        });
    // Made in Invoices & Receipts: its document has a name of its own.
    final invoice = InvoiceDoc.fromMap('made-in-invoices', const {
      'number': 'MF-INV-1', 'customerName': 'Test Agent One',
      'partyType': 'agent', 'items': [], 'totalPkr': 45000,
    });

    testWidgets('has "Open invoice" in the list where the others have '
        'Reverse, and it opens', (t) async {
      final p = await PostingFrame.open(t, server: day(), invoices: [invoice]);
      await p.tap('posting-view-posted');
      expect(p.has('posting-reverse-1'), isFalse);
      expect(p.has('posting-reverse-2'), isTrue);
      expect(p.has('posting-invoice-2'), isFalse);
      expect(t.widget<IconButton>(p.key('posting-invoice-1')).tooltip,
          'Open invoice MF-INV-1');
      await p.tap('posting-invoice-1');
      expect(p.has('invoice-save'), isTrue);
      expect(t.takeException(), isNull);
    });

    testWidgets('has it in its window where the others have Edit; the '
        'travelling dates are still changed here', (t) async {
      final p = await PostingFrame.open(t, server: day());
      await p.tap('posting-view-posted');
      await p.tap('posting-view-1');
      expect(p.say('posting-entry-via-invoice'), 'Added on the invoice '
          'itself. Its account, rate and details are changed there.');
      expect(find.text('Edit'), findsNothing);
      await p.tap('posting-entry-invoice');
      expect(p.say('posting-entry-error'), 'Invoice MF-INV-1 was not found.');
      await p.press('Edit travel dates');
      expect(p.has('posting-entry-agent'), isFalse);
      expect(p.has('posting-entry-name'), isFalse);
      expect(p.say('posting-entry-dates-only'), endsWith('are changed on '
          'invoice MF-INV-1.'));
      expect(p.has('posting-entry-travel-dates'), isTrue);
      await p.press('Back to view');
      await p.press('Close');
      await p.tap('posting-view-2');
      expect(find.text('Edit'), findsOneWidget);
      expect(p.has('posting-entry-invoice'), isFalse);
    });

    testWidgets('a hotel stay has no dates to edit here, only the invoice; a '
        'desk opens no invoice', (t) async {
      final stay = hotelRow('3', 'Test Guest One', sale: 120000,
          agent: 'AG1', invoice: 'MF-INV-1', ref: via);
      final p = await PostingFrame.open(t,
          server: FakePostingServer({'3': stay}));
      await p.tap('posting-service-hotel');
      await p.tap('posting-view-3');
      expect(p.has('posting-entry-invoice'), isTrue);
      expect(p.has('posting-entry-edit'), isFalse);
      expect(p.has('posting-entry-view-only'), isFalse);
      await t.pumpWidget(const SizedBox());
      final desk = await PostingFrame.open(t,
          desk: true, server: day()..canPost = false);
      await desk.tap('posting-view-posted');
      expect(desk.has('posting-invoice-1'), isFalse);
      await desk.tap('posting-view-1');
      expect(desk.has('posting-entry-invoice'), isFalse);
      expect(find.text('Edit travel dates'), findsOneWidget);
    });

    testWidgets('its Payments are found by the number of the invoice', (t) async {
      store.docs['invoices/made-in-invoices'] = {
        'number': 'MF-INV-1', 'customerName': 'Test Agent One',
        'partyType': 'agent', 'items': [], 'totalPkr': 45000,
      };
      final p = await PostingFrame.open(t, server: day());
      await p.tap('posting-view-posted');
      await p.tap('posting-pay-2');
      expect(p.said, 'Invoice MF-INV-2 was not found.');
      await p.tap('posting-pay-1');
      expect(find.byType(TransactionDialog), findsOneWidget);
    });
  });

  group('rows that were set aside', () {
    FakePostingServer day() => FakePostingServer({
          for (final i in [1, 2, 3])
            '$i': visaRow('$i', 'Test Traveller $i', back: true, aside: true,
                dates: (_d, _r)),
          for (final i in [4, 5])
            '$i': visaRow('$i', 'Test Traveller $i', invoice: '',
                dates: (_d, _r)),
        });

    testWidgets('are no fault to fix: the page goes on to what is ready, and '
        'they have a view of their own', (t) async {
      final p = await PostingFrame.open(t, server: day());
      expect(p.words('posting-next-step'), ['Next: post 2 ready']);
      // The step is not red for them; what it shows is as before.
      expect(p.words('posting-view-failed'), ['2', 'Failed or rejected 3']);
      Color? edge() => ((t.widget<Container>(find
                  .descendant(
                      of: p.key('posting-view-failed'),
                      matching: find.byType(Container))
                  .first)
              .decoration! as BoxDecoration)
          .border! as Border)
          .top
          .color;
      expect(edge(), isNot(cc.error));
      await p.tap('posting-more-views');
      await p.tap('posting-view-aside');
      expect(p.words('posting-more-views'), ['Set aside 3']);
      expect(p.has('posting-row-1') && !p.has('posting-row-4'), isTrue);
      // One that failed its checks is a fault.
      p.server.rows['6'] = visaRow('6', 'Test Traveller 6', back: true,
          errors: const ['Visa type is missing.']);
      await p.tap('posting-tab-single');
      await p.tap('posting-tab-bulk');
      expect(p.words('posting-next-step'), ['Next: fix 1 failed']);
      expect(edge(), cc.error);
    });

    testWidgets('the question says that saving brings one back', (t) async {
      final p = await PostingFrame.open(t, server: day());
      await p.tap('posting-delete-4');
      expect(find.text('Nothing is deleted. The row stays in the view Set '
          'aside. It is not posted while it is set aside. Saving it brings '
          'it back.'), findsOneWidget);
      await p.press('Cancel');
      await p.tap('posting-tick-all');
      await p.tap('posting-reject');
      expect(find.text('Nothing is deleted. The rows stay in the view Set '
          'aside. They are not posted while they are set aside. Saving a row '
          'brings it back.'), findsOneWidget);
    });
  });

  group('the Post window', () {
    FakePostingServer day() => FakePostingServer({
          for (final i in [1, 2, 3])
            '$i': visaRow('$i', 'Test Traveller $i', invoice: '',
                dates: (_d, _r)),
        });
    Future<PostingFrame> open(WidgetTester t, FakePostingServer s) async {
      final p = await PostingFrame.open(t, server: s);
      await p.post();
      return p;
    }

    testWidgets('stays open when the server refuses, with the ticks behind it, '
        'and the page says what the next press posted', (t) async {
      final s = day()..breakPost = const PostingFailure(
          'The month December 2026 is closed.');
      final p = await open(t, s);
      await p.text('post-rate-1', '51000');
      await p.tap('post-confirm');
      expect(p.has('post-confirm'), isTrue);
      expect(p.say('post-refused'),
          startsWith('The month December 2026 is closed.'));
      expect(p.box('post-rate-1'), '51000');
      expect(p.say('posting-picked'), startsWith('3 ticked'));
      s.breakPost = null;
      final read = s.boards;
      await p.tap('post-confirm');
      expect(p.has('post-confirm'), isFalse);
      expect(p.said, startsWith('Posted: 3 to Test Agent One on MF-INV-'));
      expect(p.say('posting-picked'), startsWith('0 ticked'));
      expect(p.say('posting-step-title'), 'Step 5 · Posted');
      expect(s.boards, greaterThan(read));
    });

    testWidgets('closed without posting: the ticks stay and nothing is read '
        'again', (t) async {
      final p = await open(t, day());
      final read = p.server.boards;
      await p.tap('post-cancel');
      expect(p.has('post-confirm'), isFalse);
      expect(p.say('posting-picked'), startsWith('3 ticked'));
      expect((p.server.boards, p.said), (read, ''));
    });

    testWidgets('rows that somebody deleted meanwhile are not called posted',
        (t) async {
      final p = await open(t, day());
      p.server.rows.remove('3');
      await p.tap('post-confirm');
      expect(p.said, allOf(
          startsWith('Posted: 2 to Test Agent One on '),
          endsWith('1 row is no longer in the Posting Center: nothing was '
              'posted for it.')));
      await t.pumpWidget(const SizedBox());
      final q = await open(t, day());
      q.server.rows.clear();
      await q.tap('post-confirm');
      expect(q.said, 'Nothing was posted: these rows are no longer in the '
          'Posting Center.');
      expect(q.say('posting-step-title'), 'Unposted entries');
    });
  });

  testWidgets('a second visa for the same passport says so: a short badge in '
      'the list, the whole sentence with it and in its window', (t) async {
    const same = 'Same passport as MF-INV-20261222-0001, travel 10 Jan 2027.';
    final p = await PostingFrame.open(t, server: FakePostingServer({
      '1': visaRow('1', 'Test Traveller One', back: true, notes: const [same],
          dates: ('2027-06-01', '2027-06-20')),
    }));
    final badge = find.text('SAME PASSPORT');
    expect(badge.hitTestable(), findsOneWidget);
    expect(t.widget<Tooltip>(find.ancestor(of: badge,
        matching: find.byType(Tooltip)).first).message, contains(same));
    await p.tap('posting-view-1');
    expect(find.text(same), findsOneWidget);
    // It holds nothing back.
    expect(p.server.rows['1']!.failed, isFalse);
  });

  group('a save that would make the same booking twice', () {
    const why = 'This is the same booking as row 4 of visa-dec.xlsx (Test '
        'Traveller One, ZZ1000001, Umrah), posted on MF-INV-20261222-0001. '
        'Nothing was saved.';
    FakePostingServer day() => FakePostingServer({
          '2': visaRow('2', 'Test Traveller Two', back: true, dates: (_d, _r)),
          '3': visaRow('3', 'Test Traveller Three', dates: (_d, _r)),
        })
          ..twin = (words: why, ids: const ['row-4']);

    testWidgets('in the pencil: says which one it is, keeps what was typed, '
        'and goes in when a person says it is another one', (t) async {
      for (final size in const [Size(1366, 768), Size(390, 664)]) {
        final p = await PostingFrame.open(t, size: size, server: day());
        await p.tap('posting-edit-2');
        await p.text('posting-edit-passportNumber', 'ZZ1000001');
        expect(p.has('posting-edit-different'), isFalse);
        await p.tap('posting-edit-save');
        expect(p.say('posting-edit-errors'), why);
        expect(p.box('posting-edit-passportNumber'), 'ZZ1000001');
        expect(p.server.rows['2']!.text('passportNumber'), 'ZZ0000002');
        await p.tap('posting-edit-different');
        expect(p.has('posting-edit-save'), isFalse);
        expect(p.server.told, [[], ['row-4']]);
        expect(p.server.rows['2']!.text('passportNumber'), 'ZZ1000001');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('another one of its kind is asked about as well; Save alone '
        'says nothing for the person', (t) async {
      final p = await PostingFrame.open(t, server: day());
      await p.tap('posting-edit-2');
      await p.text('posting-edit-passportNumber', 'ZZ1000001');
      await p.tap('posting-edit-save');
      p.server.twin = (words: '$why Two.', ids: const ['row-4', 'row-9']);
      await p.tap('posting-edit-different');
      expect(p.say('posting-edit-errors'), '$why Two.');
      await p.tap('posting-edit-save');
      await p.tap('posting-edit-different');
      expect(p.server.told, [[], ['row-4'], [], ['row-4', 'row-9']]);
      expect(p.has('posting-edit-save'), isFalse);
    });

    testWidgets('in Edit, posted or not, the same', (t) async {
      final p = await PostingFrame.open(t, server: day());
      await p.tap('posting-view-2');
      await p.tap('posting-entry-edit');
      await p.text('posting-entry-passportNumber', 'ZZ1000001');
      await p.tap('posting-entry-save');
      expect(p.say('posting-entry-error'), why);
      await p.tap('posting-entry-different');
      expect(p.has('posting-entry-save'), isFalse);
      expect(p.server.rows['2']!.text('passportNumber'), 'ZZ1000001');
      await p.tap('posting-view-posted');
      await p.tap('posting-view-3');
      await p.tap('posting-entry-edit');
      await p.text('posting-entry-passportNumber', 'ZZ1000001');
      await p.tap('posting-entry-save');
      expect(p.say('posting-entry-error'), why);
      expect(p.box('posting-entry-passportNumber'), 'ZZ1000001');
      await p.tap('posting-entry-different');
      expect(p.server.told, [[], ['row-4'], [], ['row-4']]);
      expect(p.server.rows['3']!.text('passportNumber'), 'ZZ1000001');
    });

    testWidgets('what was said stands in the window of the row, with the name '
        'of the person', (t) async {
      const said = 'A different booking from row 4 of visa-dec.xlsx (Test '
          'Traveller One, ZZ1000001, Umrah)';
      final p = await PostingFrame.open(t, server: FakePostingServer({
        '2': visaRow('2', 'Test Traveller Two', back: true, history: const [
          (at: '2026-12-22T09:30:00Z', by: 'Test Clerk One', words: said),
        ]),
      }));
      await p.tap('posting-view-2');
      expect(find.text('HISTORY'), findsOneWidget);
      expect(find.text(said), findsOneWidget);
      expect(find.textContaining('Test Clerk One · '), findsOneWidget);
    });

    test('goes to the server as the ids that were shown', () {
      const api = HttpServicePostingApi();
      expect(api.answers, isEmpty);
      expect(api.withAnswers(different: const []), same(api));
      expect((api.withAnswers(different: const ['row-4'])
              as HttpServicePostingApi).answers,
          {'different': ['row-4']});
      final asked = PostingFailure.from(409, {
        'error': why,
        'twins': [{'id': 'row-4', 'line': 4, 'words': 'row 4 of visa-dec.xlsx'}],
      });
      expect(asked.message, why);
      expect(asked.twins, ['row-4']);
      expect(const PostingFailure('No.').twins, isEmpty);
    });
  });

  group('a count the sheet has only words for', () {
    const says = 'The sheet says "2 rooms". Type a whole number.';
    const held = 'Not read: rooms';
    String? red(Desk d, String k) => d.field(k).decoration!.errorText;
    List<String> badges(Desk d) => [
          for (final b in d.t.widgetList<StatusChip>(find.descendant(
              of: d.key('posting-row-1'), matching: find.byType(StatusChip))))
            b.text,
        ];
    Future<PostingDesk> open(WidgetTester t, {Size size = _desk}) =>
        PostingDesk.open(t, [
          hotelRow('1', 'Test Guest One', agent: 'AG1', sale: 90000, rooms: 0,
              unreadRooms: '2 rooms'),
        ], size: size);

    testWidgets('its box in the pencil is empty and red, and the row waits '
        'until a number is typed', (t) async {
      final desk = await open(t);
      expect(badges(desk).first, held);
      expect(badges(desk), isNot(contains('Ready for posting')));
      expect(find.byTooltip(
          RegExp('^Rooms "2 rooms" is not a whole number')), findsOneWidget);
      await desk.tap('posting-edit-1');
      expect(desk.box('posting-edit-rooms'), '');
      expect(red(desk, 'posting-edit-rooms'), says);
      expect(red(desk, 'posting-edit-guests'), isNull);
      // Saved without a number, the row waits as it did.
      await desk.text('posting-edit-roomType', 'Triple');
      await desk.tap('posting-edit-save');
      expect(desk.server.corrections.last.fields, {'roomType': 'Triple'});
      expect(badges(desk).first, held);
      await desk.tap('posting-edit-1');
      await desk.text('posting-edit-rooms', '3');
      expect(red(desk, 'posting-edit-rooms'), isNull);
      await desk.tap('posting-edit-save');
      expect(desk.server.corrections.last.fields, {'rooms': '3'});
      expect(badges(desk).first, 'Ready for posting');
    });

    testWidgets('its window says what the sheet says, and Edit asks for the '
        'number', (t) async {
      final desk = await open(t);
      await desk.tap('posting-view-1');
      expect(find.text('Not read: the sheet says "2 rooms"'), findsOneWidget);
      await desk.tap('posting-entry-edit');
      await desk.see('posting-entry-rooms');
      expect(desk.box('posting-entry-rooms'), '');
      expect(red(desk, 'posting-entry-rooms'), says);
      await desk.text('posting-entry-rooms', '3');
      expect(red(desk, 'posting-entry-rooms'), isNull);
      await desk.tap('posting-entry-save-only');
      expect(desk.server.rows['1']!.unread, isEmpty);
    });

    testWidgets('one that is only worth knowing is red in both windows too, '
        'and holds nothing', (t) async {
      final desk = await PostingDesk.open(t,
          [visaRow('1', 'Test Traveller One', invoice: '',
              dates: (_d, _r), passengers: 'two')],
          size: _desk, visas: true, before: (s) => s.passengers = true);
      const says = 'The sheet says "two". Type a whole number.';
      expect(badges(desk).first, 'Ready for posting');
      await desk.tap('posting-edit-1');
      expect(red(desk, 'posting-edit-passengers'), says);
      await desk.text('posting-edit-passengers', '2');
      expect(red(desk, 'posting-edit-passengers'), isNull);
      await desk.press('Cancel');
      await desk.tap('posting-view-1');
      await desk.tap('posting-entry-edit');
      expect(red(desk, 'posting-entry-passengers'), says);
      await desk.text('posting-entry-passengers', '2');
      expect(red(desk, 'posting-entry-passengers'), isNull);
    });

    test('is read from the answer of the server', () {
      Map<String, String> of(Object? unread) => PostingRow.fromJson(
          {'id': 'a', 'unread': unread}).unread;
      expect(of({'rooms': '2 rooms'}), {'rooms': '2 rooms'});
      expect(of(const {}), isEmpty);
      // A server from before.
      expect(of(null), isEmpty);
    });
  });

  testWidgets('one that came back, was posted again and was then reversed by '
      'hand is not announced as come back by itself', (t) async {
    final desk = await PostingDesk.open(t, [
      visaRow('1', 'Test Traveller One', back: true, dates: (_d, _r),
          reversed: const PostingReversal('MF-INV-3', 'Test Agent One', 1,
              45000, 'Test Accounts', '2026-12-22T10:00:00Z', 'Wrong agent.')),
    ], size: _desk, visas: true);
    expect(desk.has('posting-sync-alert'), isFalse);
    // Who did it stands on its badge, and both times in its window.
    expect(find.byTooltip(
        RegExp('MF-INV-3 reversed by Test Accounts: Wrong agent[.]')),
        findsWidgets);
    await desk.tap('posting-view-1');
    expect(find.text('MF-INV-3 reversed: Wrong agent.'), findsOneWidget);
    expect(find.textContaining('MF-INV-1 reversed: Removed from invoice'),
        findsOneWidget);
  });

  testWidgets('a correction that took an entry off its account says where it '
      'went', (t) async {
    PostingEdit edit(String to, String invoice) => PostingEdit(
        by: 'Test Accounts', at: '2026-12-21T10:00:00Z', reason: '',
        changed: const [], fromAgent: 'Test Agent One', toAgent: to,
        fromAmountPkr: 45000, toAmountPkr: 45000, fromInvoice: 'MF-INV-1',
        toInvoice: invoice);
    final desk = await PostingDesk.open(t, [
      visaRow('1', 'Test Traveller One', back: true, dates: (_d, _r),
          edits: [edit('Test Agent Two', 'MF-INV-2'), edit('', '')]),
    ], size: _desk, visas: true);
    await desk.tap('posting-view-1');
    expect(find.text('Test Agent One PKR 45,000 (MF-INV-1) to Test Agent Two '
        'PKR 45,000 (MF-INV-2)'), findsOneWidget);
    expect(find.text('Test Agent One PKR 45,000 (MF-INV-1) to Unposted, no '
        'account'), findsOneWidget);
  });

  group('an entry that somebody posted meanwhile', () {
    // As the server refuses it, and as it did until the import; the words
    // send to the window he is in.
    const refused = PostingFailure('This row is posted (MF-INV-2). Open the '
        'row and press Edit, so that the invoice and the ledger move with it.');
    const before = PostingFailure('That row is posted. Open View on the row '
        'and edit it there.');
    const says = 'Somebody posted this entry meanwhile. Close this window and '
        'open it again.';

    for (final (what, open, box, save, error) in const [
      ('the pencil', ['posting-edit-2'], 'posting-edit-visaType',
          'posting-edit-save', 'posting-edit-errors'),
      ('Edit', ['posting-view-2', 'posting-entry-edit'],
          'posting-entry-visaType', 'posting-entry-save-only',
          'posting-entry-error'),
    ]) {
      testWidgets('$what says so, and the list is read again when it closes',
          (t) async {
        final desk = await PostingDesk.open(t, _day(),
            size: _desk, visas: true);
        for (final k in open) {
          await desk.tap(k);
        }
        await desk.text(box, 'Tourist');
        for (final words in [before, refused]) {
          desk.server.breakSave = words;
          await desk.tap(save);
          expect(desk.say(error), says);
        }
        // It is posted, and the page did not know.
        desk.server.rows['2'] =
            visaRow('2', 'Test Traveller Two', dates: (_d, _r));
        final read = desk.server.boards;
        await desk.press(what == 'Edit' ? 'Close' : 'Cancel');
        expect(desk.server.boards, read + 1);
        expect(desk.has('posting-row-2'), isFalse);
        await desk.tap('posting-view-posted');
        expect(desk.has('posting-row-2'), isTrue);
      });
    }

    for (final save in ['posting-entry-save', 'posting-entry-save-only']) {
      testWidgets('its account is not saved: the window says so and stays, '
          'and nothing is posted ($save)', (t) async {
        final desk = await PostingDesk.open(t, _day(),
            size: _desk, visas: true);
        await desk.tap('posting-view-2');
        await desk.tap('posting-entry-edit');
        await desk.choose('posting-entry-agent', 'Test Agent Two');
        desk.server.skips = {'2'};
        await desk.tap(save);
        expect(desk.say('posting-entry-error'),
            'The account was not saved: somebody changed this entry '
            'meanwhile. Close it and open it again.');
        expect(desk.has(save), isTrue);
        expect(desk.server.calls, ['allocate 2 AG2']);
        expect(desk.said, '');
        final read = desk.server.boards;
        await desk.press('Close');
        expect(desk.server.boards, read + 1);
      });
    }

    testWidgets('while the pencil saves it stays open, and what was saved is '
        'in the list', (t) async {
      final desk =
          await PostingDesk.open(t, _day(), size: _desk, visas: true);
      await desk.tap('posting-edit-2');
      await desk.text('posting-edit-visaType', 'Tourist');
      final hold = desk.server.holdSave = Completer<void>();
      await desk.press1('posting-edit-save');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump(const Duration(milliseconds: 300));
      expect(desk.has('posting-edit-save'), isTrue);
      await desk.answer(hold);
      expect(desk.has('posting-edit-save'), isFalse);
      expect(desk.server.rows['2']!.text('visaType'), 'Tourist');
      expect(find.text('Tourist'), findsOneWidget);
    });
  });

  group('nobody is told to do what his login may not do', () {
    Future<PostingFrame> open(WidgetTester t, {required bool desk}) {
      final s = _ordinary()..canPost = false;
      if (!desk) s..canImport = false..canSetDates = false;
      return PostingFrame.open(t,
          size: _desk, server: s, desk: true);
    }

    testWidgets('a login that may only view: the notices, their windows and '
        'the steps say what there is, and ask for nothing', (t) async {
      final p = await open(t, desk: false);
      final told = <String>[];
      void read() => told.addAll([
            for (final w in t.widgetList<Text>(find.byType(Text)))
              w.data ?? w.textSpan!.toPlainText(),
          ]);
      read();
      expect(told, contains('posted visas have NO TRAVEL DATES.'));
      for (final v in ['all', 'failed', 'unallocated', 'ready', 'posted']) {
        await p.tap('posting-view-$v');
        read();
      }
      await p.tap('posting-missing-dates-open');
      read();
      await p.tap('missing-dates-agent-AG1');
      read();
      await t.tap(find.byTooltip('Close').last);
      await t.pumpAndSettle();
      await p.tap('posting-sync-alert-view');
      read();
      expect(told, contains(endsWith('so they came back by themselves. The '
          'selling amount is kept.')));
      for (final word in [
        'click a traveller', 'add dates', 'add the', 'choose the right account',
        'fill it in', 'Use the pencil', 'press Allocate', 'Tick', 'edit it',
      ]) {
        expect(told.where((s) => s.contains(word)), isEmpty, reason: word);
      }
    });

    testWidgets('a desk that does not post is told who does, and the rest as '
        'before', (t) async {
      final p = await open(t, desk: true);
      expect(find.text('posted visas have NO TRAVEL DATES — click a traveller '
          'and add the dates in Edit.'), findsOneWidget);
      String help() => p.say('posting-step-help')!;
      await p.tap('posting-view-unallocated');
      expect(help(), contains('then press Allocate.'));
      await p.tap('posting-view-ready');
      expect(help(),
          'These rows have an account and a rate. Accounts posts them.');
      await p.tap('posting-view-posted');
      expect(help(), 'Posted rows with their invoice and payment status. '
          'Click a row to view it whole.');
      await p.tap('posting-sync-alert-view');
      expect(find.textContaining('choose the right account and save. '
          'Accounts posts it.'), findsOneWidget);
    });
  });

  group('on a phone every button is a finger wide', () {
    void of(String what, Size size, List<String> press,
        {FakePostingServer Function()? server}) {
      testWidgets('$what, ${size.width.toInt()} wide', (t) async {
        final p = await PostingFrame.open(t,
            size: size,
            server: server?.call() ??
                (_ordinary()..canDelete = true..canFullImport = true),
            file: () async => (
                  name: 'stays.csv',
                  bytes: Uint8List.fromList(
                      utf8.encode('Guest name,Hotel\nTest Guest One,x\n')),
                ));
        for (final k in press) {
          k.startsWith('posting-row-') ? await p.tick(k) : await p.tap(k);
        }
        expect(p.small, isEmpty);
        expect(t.takeException(), isNull);
      });
    }

    for (final size in const [Size(390, 664), Size(360, 740)]) {
      of('the page', size, const []);
      of('the notices', size,
          const ['posting-missing-dates-alert', 'posting-sync-alert']);
      of('what stands behind "More"', size, const ['posting-more']);
      of('the window of a row', size, const ['posting-view-5']);
      of('the list on its own', size,
          const ['posting-more', 'posting-view-more']);
    }
    const phone = Size(360, 740);
    of('what stands behind the ticks', phone,
        const ['posting-row-6', 'posting-bar-more']);
    of('Set aside', phone,
        const ['posting-row-6', 'posting-bar-more', 'posting-reject']);
    of('Delete', phone, const ['posting-delete-6']);
    of('Edit', phone, const ['posting-view-6', 'posting-entry-edit']);
    of('the pencil', phone, const ['posting-edit-6']);
    of('what is posted', phone, const ['posting-view-posted']);
    of('Reverse', phone, const ['posting-view-posted', 'posting-reverse-3']);
    of('the import history', phone,
        const ['posting-more', 'posting-history-open']);
    of('Review', phone,
        const ['posting-sync-alert', 'posting-sync-alert-check']);
    of('the rows that came back', phone,
        const ['posting-sync-alert', 'posting-sync-alert-view']);
    of('the visas without dates', phone,
        const ['posting-missing-dates-alert', 'posting-missing-dates-open']);
    of('the payments of an invoice', phone,
        const ['posting-view-posted', 'posting-pay-3']);
    const hotel = 'posting-service-hotel';
    of('a list of stays', phone, const [hotel], server: FakeImportServer.new);
    of('Edit of a stay', phone,
        const [hotel, 'posting-view-h5', 'posting-entry-edit'],
        server: FakeImportServer.new);
    of('the check of a sheet', phone, const [hotel, 'posting-import'],
        server: () => FakeImportServer(answer: likeCheckAnswer()));
  });

  test('what an answer that is no yes means', () {
    PostingFailure of(int status, Map<String, dynamic> answer,
            {bool wrote = false}) =>
        PostingFailure.from(status, answer, wrote: wrote);
    final closed = of(403, {
      'error': 'This service is not open to your login.',
      'services': ['hotel', 'transport', 'a service of tomorrow'],
    });
    expect(closed.message, 'This service is not open to your login.');
    expect(closed.services, ['hotel', 'transport']);
    expect(of(403, {'error': 'not authorised'}).message,
        'Your login is not allowed to do this.');
    expect(of(409, {'error': 'Somebody changed it.'}).message,
        'Somebody changed it.');
    // A gateway that gave up waiting: it may be stored all the same.
    expect(of(502, {}, wrote: true).unanswered, isTrue);
    expect(of(502, {}).unanswered, isFalse);
    expect(of(409, {'error': 'No.'}, wrote: true).unanswered, isFalse);
    expect(of(502, {}).message, 'That did not work. Try again.');
  });
}
