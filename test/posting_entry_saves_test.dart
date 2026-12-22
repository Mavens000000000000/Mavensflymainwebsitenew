// What the Posting Center's windows save, and what they show of it
// (Release 4): only what somebody changed is sent, so an old rate or an
// old date cannot come back, and a cost in riyals stays in riyals; a
// visa's row leaves its popup as soon as its save is answered; the words
// say what was saved and how many are left; nothing of one service stays
// on screen under another; an entry with the name of a traveller already
// invoiced is shown to a person before it is posted.
//
// Every name, passport and account here is made up. Run with
// TZ=Asia/Karachi as well as plainly: the times are this computer's.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart' show finTxnsProvider;
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart'
    show InvoiceDoc, InvoiceItem;
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show invoicesProvider;
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/travel_dates_editor.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart'
    show StatusChip;

import 'support/fake_posting_server.dart';

const _d = '2027-01-10', _r = '2027-01-25';

Future<FakePostingServer> _open(WidgetTester t, List<PostingRow> rows,
    {bool canPost = true,
    bool canImport = true,
    bool canSetDates = true,
    ConsolePalette theme = ConsolePalette.light,
    Size size = const Size(1900, 1100),
    List<InvoiceDoc> invoices = const [],
    Stream<List<InvoiceDoc>>? invoiceList,
    void Function(FakePostingServer)? before}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final server = FakePostingServer({for (final r in rows) r.id: r})
    ..canPost = canPost
    ..canImport = canImport
    ..canSetDates = canSetDates;
  before?.call(server);
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(server),
      visaTravelApiProvider.overrideWithValue(server),
      fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
      if (invoices.isNotEmpty || invoiceList != null)
        invoicesProvider
            .overrideWith((_) => invoiceList ?? Stream.value(invoices)),
    ],
    child: MaterialApp(
        theme: consoleTheme(theme, AppTheme.console),
        home: const Scaffold(body: ServicePostingScreen())),
  ));
  await t.pumpAndSettle();
  server.calls.clear();
  return server;
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Two lines of an invoice nobody is matched to: one for one entry, one
/// for three.
const StuckLine _second = (line: 1, title: 'Umrah visas, second group',
    amountPkr: 52000, single: true, named: false);
const StuckLine _group = (line: 2, title: 'Umrah visas, third group',
    amountPkr: 135000, single: false, named: false);

/// [text] in the Post window.
Finder _inPost(String text) =>
    find.descendant(of: find.byType(Dialog), matching: find.text(text));

/// [text] in the window on top, not in the list behind it.
Finder _inCard(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));
Future<void> _tap(WidgetTester t, String k) async {
  await t.ensureVisible(_key(k));
  await t.pumpAndSettle();
  await t.tap(_key(k));
  await t.pumpAndSettle();
}

/// Opens the card of row [id] from the table, in its Edit.
Future<void> _editRow(WidgetTester t, String id, {String view = 'posted'}) async {
  await _tap(t, 'posting-view-$view');
  await _tap(t, 'posting-view-$id');
  await _tap(t, 'posting-entry-edit');
}

/// Taps the day [day] in the calendar of the date box [key].
Future<void> _pickDay(WidgetTester t, String key, int day) async {
  await _tap(t, key);
  await t.tap(find.text('$day').last);
  await t.pump();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

Future<void> _clear(WidgetTester t, String key) async {
  await t.tap(find.descendant(of: _key(key), matching: find.byTooltip('Clear')));
  await t.pumpAndSettle();
}

Future<void> _account(WidgetTester t, String name) async {
  await _tap(t, 'posting-entry-agent');
  await t.tap(find.text(name).last);
  await t.pumpAndSettle();
}

/// One moment reads differently on a Lahore computer and on a UTC one,
/// and both are right. Another zone is not checked.
void _onThisClock(String actual, {required Object lahore, required Object utc}) {
  final offset = DateTime(2026, 12, 20).timeZoneOffset;
  if (offset == const Duration(hours: 5)) {
    expect(actual, lahore, reason: 'on a Lahore computer');
  } else if (offset == Duration.zero) {
    expect(actual, utc, reason: 'on a UTC computer');
  }
}

String _said(WidgetTester t) => [
      for (final w in t.widgetList<Text>(find.descendant(
          of: find.byType(SnackBar), matching: find.byType(Text))))
        w.data ?? '',
    ].join(' ');

String _error(WidgetTester t) =>
    t.widget<Text>(_key('posting-entry-error')).data ?? '';

void main() {
  group('a text that is not a date', () {
    test('is shown as it stands and is never taken for another day', () {
      expect(travelDate('2027-01-10'), '10 Jan 2027');
      expect(travelDate(''), '');
      expect(travelDate('30/02/2027'), '30/02/2027');
      expect(travelDate('2027-02-30'), '2027-02-30');
      expect(travelDate('2027-13-45'), '2027-13-45');
      expect(ymdDate('2027-02-30'), isNull);
      expect(ymdDate('after Eid, maybe'), isNull);
      expect(TravelDatesEditor.problem('30/02/2027', _r),
          contains('"30/02/2027" is not a date'));
      expect(TravelDatesEditor.problem(_d, _r), isNull);
    });

    testWidgets('does not break the card, and can be cleared or replaced',
        (t) async {
      final s = await _open(
          t, [visaRow('1', 'Test Traveller One', sheet: ('30/02/2027', _r))]);
      await _editRow(t, '1');
      expect(t.takeException(), isNull);
      expect(_inCard('30/02/2027'), findsOneWidget);
      expect(find.textContaining('"30/02/2027" is not a date'), findsOneWidget);
      // Picked in its place: the calendar opens on the other date's month.
      await _pickDay(t, 'travel-departure', 12);
      expect(_inCard('12 Jan 2027'), findsOneWidget);
      expect(find.textContaining('is not a date'), findsNothing);
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, 'dates 1 2027-01-12/$_r seen=30/02/2027/$_r');
    });
  });

  group('the posted entry sends only what was changed', () {
    testWidgets('a rate alone: no account, no cost, and the dates as shown',
        (t) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller One', dates: (_d, _r), cost: 30000),
      ]);
      await _editRow(t, '1');
      await t.enterText(_key('posting-entry-salePkr'), '52000');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single,
          'editPosted 1 agent= {salePkr: 52000, travelDate: $_d, returnDate: $_r} seen=$_d/$_r');
      expect(_said(t), 'Saved: Test Agent One, invoice MF-INV-1, PKR 52,000.');
    });

    testWidgets('from the full-screen list of travellers as well: the list '
        'there shows the new rate', (t) async {
      final s = await _open(
          t, [visaRow('1', 'Test Traveller One', dates: (_d, _r))]);
      await _tap(t, 'posting-view-posted');
      await _tap(t, 'posting-view-more');
      Finder there(Finder f) => find.descendant(
          of: find.ancestor(of: _key('posting-full-page'),
              matching: find.byType(Dialog)), matching: f);
      expect(there(find.text('45,000')), findsOneWidget);
      await t.tap(there(_key('posting-view-1')));
      await t.pumpAndSettle();
      await _tap(t, 'posting-entry-edit');
      await t.enterText(_key('posting-entry-salePkr'), '46000');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, startsWith('editPosted 1 agent= {salePkr: 46000'));
      expect(there(find.text('46,000')), findsOneWidget);
      expect(there(find.text('45,000')), findsNothing);
      expect(_said(t), contains('Saved'));
    });

    testWidgets('another account and a cost', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', cost: 30000)]);
      await _editRow(t, '1');
      await _tap(t, 'posting-entry-posted-more');
      expect(find.textContaining('A vendor bill that is paid, or dated in a '
          'closed month, is never changed here.'), findsOneWidget);
      await _account(t, 'Test Agent Two');
      await t.ensureVisible(_key('posting-entry-cost'));
      await t.enterText(_key('posting-entry-cost'), '31000');
      await t.enterText(_key('posting-entry-reason'), 'wrong agent');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single,
          'editPosted 1 agent=AG2 {travelDate: , returnDate: } cost=V1/31000 '
          'reason=wrong agent seen=/');
      expect(_said(t), startsWith('Moved to Test Agent Two: invoice MF-INV-9'));
    });

    testWidgets('a cost typed without a vendor is not dropped in silence',
        (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One')]);
      await _editRow(t, '1');
      await t.ensureVisible(_key('posting-entry-cost'));
      await t.enterText(_key('posting-entry-cost'), '30000');
      await _tap(t, 'posting-entry-save');
      expect(_error(t),
          'Choose the vendor for this cost, or clear the cost.');
      expect(s.calls, isEmpty);
    });

    testWidgets('nothing changed: nothing is sent', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', cost: 30000)]);
      await _editRow(t, '1');
      await _tap(t, 'posting-entry-save');
      expect(_error(t), 'Nothing was changed, so nothing was saved.');
      expect(s.calls, isEmpty);
    });

    testWidgets('dates alone go to travel tracking, with the reason, and an '
        'empty rate is no change', (t) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller One', dates: (_d, _r), sale: 0),
      ]);
      await _editRow(t, '1');
      await _pickDay(t, 'travel-departure', 12);
      await t.ensureVisible(_key('posting-entry-reason'));
      await t.enterText(_key('posting-entry-reason'), 'ticket changed');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single,
          'dates 1 2027-01-12/$_r reason=ticket changed seen=$_d/$_r');
      expect(_said(t), 'Travel dates saved for Test Traveller One: '
          '12 Jan 2027 to 25 Jan 2027.');
    });

    testWidgets('dates cleared on purpose are sent as cleared', (t) async {
      final s = await _open(
          t, [visaRow('1', 'Test Traveller One', sheet: (_d, _r))]);
      await _editRow(t, '1');
      await _clear(t, 'travel-departure');
      await _clear(t, 'travel-return');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, 'dates 1 / seen=$_d/$_r');
      expect(_said(t), 'Travel dates taken off Test Traveller One.');
      expect(_key('posting-missing-dates-alert'), findsOneWidget);
    });

    testWidgets('picked but not saved is not shown as saved', (t) async {
      await _open(t, [visaRow('1', 'Test Traveller One', dates: (_d, _r))]);
      await _editRow(t, '1');
      await _pickDay(t, 'travel-departure', 12);
      await _tap(t, 'posting-entry-back');
      expect(_inCard(_d), findsOneWidget);
      expect(find.text('2027-01-12'), findsNothing);
      // The view names each date once.
      expect(_inCard(_r), findsOneWidget);
      expect(_inCard('Travel date'), findsNothing);
    });

    testWidgets('a ticket has its own travel date box, as before', (t) async {
      final s = await _open(t, [], before: (s) {
        s.hotels = [
          visaRow('5', 'Test Traveller Five', sheet: (_d, '')),
        ];
      });
      await _tap(t, 'posting-service-hotel');
      await _editRow(t, '5');
      expect(_key('posting-entry-travel-dates'), findsNothing);
      await t.enterText(_key('posting-entry-travelDate'), '2027-02-01');
      s.rows['5'] = s.hotels.single;
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, 'editPosted 5 agent= {travelDate: 2027-02-01}');
    });
  });

  group('who may change what on a posted visa', () {
    testWidgets('a desk that may set the dates gets those, and nothing else',
        (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One')],
          canPost: false);
      await _editRow(t, '1');
      expect(_key('posting-entry-travel-dates'), findsOneWidget);
      expect(_key('posting-entry-dates-only'), findsOneWidget);
      for (final k in ['agent', 'salePkr', 'name', 'vendor', 'cost']) {
        expect(_key('posting-entry-$k'), findsNothing, reason: k);
      }
      await t.tap(_key('travel-departure'));
      await t.pumpAndSettle();
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, startsWith('dates 1 '));
      expect(_said(t), contains('the return date is still missing'));
    });

    testWidgets('a login that may not, sees it only', (t) async {
      await _open(t, [visaRow('1', 'Test Traveller One')],
          canPost: false, canSetDates: false);
      await _tap(t, 'posting-view-posted');
      await _tap(t, 'posting-view-1');
      expect(_key('posting-entry-view-only'), findsOneWidget);
      expect(_key('posting-entry-edit'), findsNothing);
    });
  });

  group('an entry that is not posted yet', () {
    testWidgets('is posted when it is saved with an account; the unchanged '
        'rate and dates are not sent', (t) async {
      final s = await _open(
          t, [visaRow('1', 'Test Traveller One', back: true, dates: (_d, _r))]);
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      expect(find.text('Save & post to account'), findsOneWidget);
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['allocate 1 AG2', 'post 1 AG2 rates={}']);
      expect(find.textContaining('Saved — Test Traveller One posted into '
          'Test Agent Two account (invoice MF-INV-7, PKR 45,000).'),
          findsOneWidget);
      expect(find.textContaining('Nothing is left in this list.'), findsOneWidget);
      expect(find.text('0 Visa rows back to Unposted'), findsOneWidget);
    });

    testWidgets('that could not be posted keeps the account and the new rate, '
        'also when the window is closed with Close', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)],
          before: (s) => s.blockPost = 'Rate required');
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      await t.enterText(_key('posting-entry-salePkr'), '52000');
      await _tap(t, 'posting-entry-save');
      expect(_error(t), 'Saved, but not posted: Rate required.');
      expect(s.calls,
          ['update 1 {salePkr: 52000}', 'allocate 1 AG2', 'post 1 AG2 rates={}']);
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      // The list behind shows the new rate, and so does the card.
      expect(find.text('PKR 52,000'), findsOneWidget);
      s.calls.clear();
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      expect(find.widgetWithText(TextField, '52000'), findsOneWidget);
      expect(find.text('Test Agent Two'), findsWidgets);
      await t.enterText(_key('posting-entry-name'), 'Test Traveller Uno');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.first, 'update 1 {name: Test Traveller Uno}');
      expect(s.rows['1']!.salePkr, 52000);
    });

    testWidgets('closed by a tap beside the window: the list hears of it too',
        (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)],
          before: (s) => s.blockPost = 'Rate required');
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      await t.enterText(_key('posting-entry-salePkr'), '52000');
      await _tap(t, 'posting-entry-save');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(_key('posting-entry-title'), findsNothing);
      expect(find.text('PKR 52,000'), findsOneWidget);
      expect(s.rows['1']!.agentId, 'AG2');
    });

    testWidgets('no account chosen: saved, and the popup shows the new rate',
        (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)]);
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await t.enterText(_key('posting-entry-salePkr'), '52000');
      expect(find.text('Save changes'), findsOneWidget);
      // The list cannot be read again: the row shows the new rate anyway.
      s.failBoard = 'Could not reach the server.';
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['update 1 {salePkr: 52000}']);
      expect(find.text('PKR 52,000'), findsOneWidget);
      expect(find.textContaining('Entry saved. Choose an agent account'),
          findsOneWidget);
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent One');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.skip(1), ['allocate 1 AG1', 'post 1 AG1 rates={}']);
      expect(s.rows['1']!.salePkr, 52000);
    });

    testWidgets('a login that may not post chooses the account, and is told '
        'who posts it', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)],
          canPost: false);
      await _editRow(t, '1', view: 'unallocated');
      await _account(t, 'Test Agent Two');
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.text('Save & post to account'), findsNothing);
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['allocate 1 AG2']);
      expect(_said(t), 'Saved. Test Agent Two is chosen; Accounts posts it.');
    });

    testWidgets('a rate typed "PKR 52,000" is posted at 52,000, and an emptied '
        'one at no rate', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)]);
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      await t.enterText(_key('posting-entry-salePkr'), '');
      await _tap(t, 'posting-entry-save');
      expect(_error(t), startsWith('Saved, but not posted: add the selling '
          'rate first'));
      expect(s.calls, ['update 1 {salePkr: }', 'allocate 1 AG2']);
      expect(s.rows['1']!.salePkr, 0);
      s.calls.clear();
      await t.enterText(_key('posting-entry-salePkr'), 'PKR 52,000');
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['update 1 {salePkr: PKR 52,000}', 'post 1 AG2 rates={}']);
      expect(find.textContaining('PKR 52,000).'), findsOneWidget);
    });

    testWidgets('the rate a colleague corrected meanwhile is the one that is '
        'posted', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)]);
      s.rows['1'] = s.rows['1']!.saved(fields: {'salePkr': 52000});
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      // This list is older: it still shows the old rate.
      expect(find.widgetWithText(TextField, '45000'), findsOneWidget);
      await _account(t, 'Test Agent Two');
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['allocate 1 AG2', 'post 1 AG2 rates={}']);
      expect(find.textContaining('(invoice MF-INV-7, PKR 52,000)'), findsOneWidget);
    });

    testWidgets('its account can be taken off again', (t) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller One', back: true)
            .saved(agentId: 'AG1', agentName: 'Test Agent One'),
      ]);
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      expect(find.text('Save & post to account'), findsOneWidget);
      await _account(t, 'Choose account');
      expect(find.text('Save changes'), findsOneWidget);
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['allocate 1 ']);
      expect(s.rows['1']!.agentId, '');
    });

    testWidgets('Save only keeps the correction and the account, and posts '
        'nothing', (t) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller One', back: true)
            .saved(agentId: 'AG1', agentName: 'Test Agent One'),
      ]);
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _tap(t, 'posting-entry-save-only');
      expect(_error(t), 'Nothing was changed, so nothing was saved.');
      expect(s.calls, isEmpty);
      await t.enterText(_key('posting-entry-name'), 'Test Traveller Uno');
      await _tap(t, 'posting-entry-save-only');
      expect(s.calls, ['update 1 {name: Test Traveller Uno}']);
      expect(s.rows['1']!.posted, isFalse);
      expect(find.textContaining('Saved, not posted. The account chosen is '
          'Test Agent One. 1 left in this list.'), findsOneWidget);
      // Another account, and still nothing posted.
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      await _tap(t, 'posting-entry-save-only');
      expect(s.calls.last, 'allocate 1 AG2');
      expect(find.textContaining('The account chosen is Test Agent Two.'),
          findsOneWidget);
    });

    testWidgets('Save only stands beside Save & post, and nowhere else',
        (t) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller One', back: true),
        visaRow('2', 'Test Traveller Two', back: true, aside: true),
        visaRow('3', 'Test Traveller Three'),
      ]);
      await _editRow(t, '1', view: 'unallocated');
      // No account yet: Save changes posts nothing either.
      expect(_key('posting-entry-save-only'), findsNothing);
      await _account(t, 'Test Agent Two');
      expect(_key('posting-entry-save-only'), findsOneWidget);
      expect(find.text('Save & post to account'), findsOneWidget);
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      await _editRow(t, '2', view: 'failed');
      await _account(t, 'Test Agent Two');
      expect(_key('posting-entry-save-only'), findsNothing);
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      await _editRow(t, '3');
      expect(_key('posting-entry-save-only'), findsNothing);
      expect(s.calls, isEmpty);
    });

    testWidgets('its vendor bill is raised with it, and the message says so',
        (t) async {
      await _open(t, [
        visaRow('1', 'Test Traveller One', back: true, cost: 30000),
      ]);
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      await _tap(t, 'posting-entry-save');
      expect(find.textContaining('PKR 45,000). Vendor bill of PKR 30,000 raised '
          'for Test Vendor One.'), findsOneWidget);
    });

    testWidgets('no answer to the posting: it says so, and the list is read '
        'again when the window is closed', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)],
          before: (s) => s.loseAnswer = true);
      // The account is chosen already, so nothing but the posting is sent.
      s.rows['1'] = s.rows['1']!.saved(agentId: 'AG1', agentName: 'Test Agent One');
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent One');
      await _tap(t, 'posting-entry-save');
      expect(_error(t), 'Saved. No answer came for the posting. Close this '
          'window: the list shows whether it went through.');
      // Pressed again: it is never posted twice.
      await _tap(t, 'posting-entry-save');
      expect(_error(t), 'This entry is posted already. Close this window: the '
          'list shows its invoice.');
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      expect(find.text('0 Visa rows back to Unposted'), findsOneWidget);
    });

    testWidgets('a save that is refused: the list is read again when the '
        'window is closed', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One')],
          before: (s) => s.refuseEdit = 'Somebody changed this entry.');
      await _editRow(t, '1');
      await t.enterText(_key('posting-entry-salePkr'), '52000');
      await _tap(t, 'posting-entry-save');
      expect(_error(t), 'Somebody changed this entry.');
      final boards = s.boards;
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      expect(s.boards, boards + 1);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('the window stays while a save is under way', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)]);
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      await t.enterText(_key('posting-entry-salePkr'), '52000');
      final slow = s.holdSave = Completer<void>();
      await _tap(t, 'posting-entry-save');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(_key('posting-entry-title'), findsOneWidget);
      slow.complete();
      await t.pumpAndSettle();
      expect(_key('posting-entry-title'), findsNothing);
      expect(find.textContaining('Saved — Test Traveller One posted into'),
          findsOneWidget);
    });

    testWidgets('the pencil sends only what was changed', (t) async {
      final s = await _open(
          t, [visaRow('1', 'Test Traveller One', back: true, dates: (_d, _r))]);
      await _tap(t, 'posting-view-unallocated');
      await _tap(t, 'posting-edit-1');
      // It shows the dates tracking has, which the row's own fields lack.
      expect(find.widgetWithText(TextField, _d), findsOneWidget);
      await t.enterText(_key('posting-edit-name'), 'Test Traveller Uno');
      await _tap(t, 'posting-edit-save');
      expect(s.calls.single, 'update 1 {name: Test Traveller Uno}');
      await _tap(t, 'posting-edit-1');
      await t.enterText(_key('posting-edit-returnDate'), '2027-01-30');
      await _tap(t, 'posting-edit-save');
      expect(s.calls.last,
          'update 1 {returnDate: 2027-01-30, travelDate: $_d} seen=$_d/$_r');
    });
  });

  group('the price in riyals and the Description of the old invoice', () {
    const sar = (currency: 'SAR', amount: '600', rate: '75');
    const words = 'Group of twelve, December';
    String box(WidgetTester t, String k) =>
        t.widget<TextField>(_key(k)).controller!.text;
    Future<FakePostingServer> card(WidgetTester t,
        {bool canPost = true, PostingFx? price = sar}) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller One',
            back: true, pricedAt: price, description: words),
      ], canPost: canPost);
      await _tap(t, 'posting-sync-alert-view');
      await _tap(t, 'returned-row-1');
      expect(_inCard('SAR 600 at ROE 75'),
          price == null ? findsNothing : findsOneWidget);
      expect(_inCard(words), findsOneWidget);
      await _tap(t, 'posting-entry-edit');
      return s;
    }

    testWidgets('are in their boxes, and go on the new invoice untouched',
        (t) async {
      final s = await card(t);
      expect(box(t, 'fx-convert-Rate-amount'), '600');
      expect(box(t, 'fx-convert-Rate-roe'), '75');
      expect(box(t, 'posting-entry-description'), words);
      await _account(t, 'Test Agent Two');
      await _tap(t, 'posting-entry-save');
      expect(s.calls, [
        'allocate 1 AG2',
        'post 1 AG2 rates={} description="$words"',
      ]);
      expect(s.rows['1']!.pricedAt, sar);
    });

    testWidgets('another price in riyals fills the rupees and is kept with '
        'them', (t) async {
      final s = await card(t);
      await _account(t, 'Test Agent Two');
      await t.ensureVisible(_key('fx-convert-Rate-amount'));
      await t.enterText(_key('fx-convert-Rate-amount'), '610');
      await t.pump();
      expect(box(t, 'posting-entry-salePkr'), '45,750');
      await t.enterText(_key('posting-entry-description'), '');
      await _tap(t, 'posting-entry-save');
      expect(s.calls, [
        'update 1 {salePkr: 45,750} price=SAR 610 at 75 description=""',
        'allocate 1 AG2',
        'post 1 AG2 rates={}',
      ]);
      expect(s.rows['1']!.salePkr, 45750);
    });

    testWidgets('rupees typed by hand are no longer that price', (t) async {
      final s = await card(t, canPost: false);
      await t.ensureVisible(_key('posting-entry-salePkr'));
      await t.enterText(_key('posting-entry-salePkr'), '46000');
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['update 1 {salePkr: 46000} price=none']);
    });

    testWidgets('a Description is kept for the posting that comes later',
        (t) async {
      final s = await card(t, price: null);
      await _account(t, 'Test Agent Two');
      await t.ensureVisible(_key('posting-entry-description'));
      await t.enterText(_key('posting-entry-description'), 'Group of nine');
      await _tap(t, 'posting-entry-save-only');
      expect(s.calls,
          ['update 1 {} description="Group of nine"', 'allocate 1 AG2']);
      await _tap(t, 'returned-row-1');
      expect(_inCard('Group of nine'), findsOneWidget);
    });

    testWidgets('riyals without a rate are not dropped in silence', (t) async {
      final s = await card(t);
      await t.ensureVisible(_key('fx-convert-Rate-roe'));
      await t.enterText(_key('fx-convert-Rate-roe'), '');
      await t.pump();
      await _tap(t, 'posting-entry-save');
      expect(_error(t), contains('Rate is typed in SAR but has no ROE'));
      expect(s.calls, isEmpty);
      // Left as it was: nothing of it stands in the way any more.
      await _tap(t, 'posting-entry-back');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.last, startsWith('post 1 AG2'));
    });

    testWidgets('a posted entry says its price, and has no box for it here',
        (t) async {
      await _open(t, [visaRow('1', 'Test Traveller One', pricedAt: sar)]);
      await _tap(t, 'posting-view-posted');
      await _tap(t, 'posting-view-1');
      expect(_inCard('SAR 600 at ROE 75'), findsOneWidget);
      await _tap(t, 'posting-entry-edit');
      expect(_key('posting-entry-fx'), findsNothing);
      expect(_key('posting-entry-description'), findsNothing);
    });

    testWidgets('several for one agent: the popup says where, and the Post '
        'window has the Description they share', (t) async {
      final s = await _open(t, [
        for (final i in ['1', '2'])
          visaRow(i, 'Test Traveller $i',
              back: true, pricedAt: sar, description: words),
      ]);
      await _tap(t, 'posting-sync-alert-view');
      expect(find.textContaining('Several for one agent? Tick them in the '
          'list and press Post to account.'), findsOneWidget);
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      await _tap(t, 'posting-view-unallocated');
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Post to account').last);
      await t.pumpAndSettle();
      expect(box(t, 'post-description'), words);
      expect(s.calls, isEmpty);
    });
  });

  group('the vendor cost of a posted entry, in riyals', () {
    const sar = (currency: 'SAR', amount: '400', rate: '75');
    String box(WidgetTester t, String k) =>
        t.widget<TextField>(_key(k)).controller!.text;
    Future<void> type(WidgetTester t, String k, String text) async {
      await t.ensureVisible(_key(k));
      await t.enterText(_key(k), text);
      await t.pump();
    }

    Future<FakePostingServer> card(WidgetTester t,
        {PostingFx? cost = sar, Size size = const Size(1900, 1100)}) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller One',
            dates: (_d, _r), cost: 30000, costFx: cost),
      ], size: size);
      await _tap(t, 'posting-view-posted');
      await t.ensureVisible(_key('posting-row-1'));
      await _tap(t, 'posting-view-1');
      expect(_inCard('Test Vendor One · PKR 30,000'), findsOneWidget);
      expect(_inCard('SAR 400 at ROE 75'),
          cost == null ? findsNothing : findsOneWidget);
      await _tap(t, 'posting-entry-edit');
      return s;
    }

    testWidgets('is in its boxes, and a new rate leaves it alone', (t) async {
      final s = await card(t);
      expect(box(t, 'fx-convert-Cost-amount'), '400');
      expect(box(t, 'fx-convert-Cost-roe'), '75');
      expect(box(t, 'posting-entry-cost'), '30000');
      // Two short sentences; the rest behind "More".
      expect(find.text('This entry is posted. What you save here also changes '
          'its invoice and the ledger.'), findsOneWidget);
      const rest = [
        'Another account: the entry leaves Test Agent One at once.',
        'Another rate: the invoice, the statement and the balance take the '
            'new amount.',
        'Another vendor cost: the old vendor bill is cancelled and a new one '
            "is raised under the invoice's next cost number, in the currency "
            'you enter. A vendor bill that is paid, or dated in a closed '
            'month, is never changed here.',
        'Nothing is entered twice, and every correction is kept in the '
            'history of the entry.',
      ];
      for (final s in rest) {
        expect(find.text(s), findsNothing);
      }
      await _tap(t, 'posting-entry-posted-more');
      for (final s in rest) {
        expect(find.text(s), findsOneWidget);
      }
      await _tap(t, 'posting-entry-posted-more');
      expect(find.text(rest.first), findsNothing);
      await type(t, 'posting-entry-salePkr', '52000');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, 'editPosted 1 agent= {salePkr: 52000, '
          'travelDate: $_d, returnDate: $_r} seen=$_d/$_r');
      expect(s.rows['1']!.costFx, sar);
      expect(_said(t), 'Saved: Test Agent One, invoice MF-INV-1, PKR 52,000.');
    });

    testWidgets('another price in riyals fills the rupees; the words name the '
        'new bill and the old one', (t) async {
      final s = await card(t);
      await type(t, 'fx-convert-Cost-amount', '410');
      expect(box(t, 'posting-entry-cost'), '30,750');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, 'editPosted 1 agent= {travelDate: $_d, '
          'returnDate: $_r} cost=V1/30750 at SAR 410 x 75 seen=$_d/$_r');
      expect(_said(t), 'Saved: Test Agent One, invoice MF-INV-1, PKR 45,000. '
          'Vendor bill MF-INV-1-COST-2 of PKR 30,750 raised for Test Vendor '
          'One; MF-INV-1-COST-1 is voided.');
      await _tap(t, 'posting-view-1');
      expect(_inCard('Test Vendor One · PKR 30,750'), findsOneWidget);
      expect(_inCard('SAR 410 at ROE 75'), findsOneWidget);
    });

    testWidgets('the same rupees from another price and rate, with a date: '
        'the cost is not dropped', (t) async {
      final s = await card(t);
      await _pickDay(t, 'travel-departure', 12);
      await type(t, 'fx-convert-Cost-amount', '300');
      await type(t, 'fx-convert-Cost-roe', '100');
      expect(box(t, 'posting-entry-cost'), '30,000');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, startsWith('editPosted 1 agent= {travelDate: '
          '2027-01-12, returnDate: $_r} cost=V1/30000 at SAR 300 x 100'));
    });

    testWidgets('typed again as it was, it is no change', (t) async {
      final s = await card(t);
      await type(t, 'fx-convert-Cost-amount', '400.00');
      await _tap(t, 'posting-entry-save');
      expect(_error(t), 'Nothing was changed, so nothing was saved.');
      expect(s.calls, isEmpty);
    });

    testWidgets('rupees typed over it by hand are a cost in rupees',
        (t) async {
      final s = await card(t);
      await type(t, 'posting-entry-cost', '31000');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, contains(' cost=V1/31000 seen='));
      expect(s.rows['1']!.costFx, isNull);
    });

    testWidgets('riyals without a rate are not dropped in silence, and going '
        'back leaves the cost as it was', (t) async {
      final s = await card(t);
      await type(t, 'fx-convert-Cost-roe', '');
      await type(t, 'posting-entry-salePkr', '52000');
      await _tap(t, 'posting-entry-save');
      expect(_error(t), 'Cost is typed in SAR but has no ROE, so it has no '
          'rupee amount. Type the ROE beside it, or change its currency to '
          'PKR. Nothing was saved.');
      expect(s.calls, isEmpty);
      await _tap(t, 'posting-entry-back');
      await _tap(t, 'posting-entry-edit');
      expect(box(t, 'fx-convert-Cost-roe'), '75');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, isNot(contains('cost')));
      expect(s.rows['1']!.costFx, sar);
    });

    testWidgets('a cost taken off: the bill is voided, and it says so',
        (t) async {
      final s = await card(t);
      await _tap(t, 'posting-entry-vendor');
      await t.tap(find.text('No vendor cost').last);
      await t.pumpAndSettle();
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, contains('} cost off seen='));
      expect(_said(t), endsWith('Vendor bill MF-INV-1-COST-1 is voided.'));
      expect(s.rows['1']!.costPkr, 0);
    });

    testWidgets('a cost in rupees has no other price, and stays in rupees',
        (t) async {
      final s = await card(t, cost: null);
      expect(_key('fx-convert-Cost-amount'), findsNothing);
      expect(_key('posting-entry-cost-fx'), findsOneWidget);
      await type(t, 'posting-entry-cost', '31000');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, contains(' cost=V1/31000 seen='));
    });

    testWidgets('moved to another account, its bill goes with it, and the '
        'words say so', (t) async {
      final s = await card(t);
      await _account(t, 'Test Agent Two');
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, isNot(contains('cost')));
      expect(_said(t), endsWith('no longer carries this entry. Vendor bill '
          'MF-INV-9-COST-1 of PKR 30,000 raised for Test Vendor One; '
          'MF-INV-1-COST-1 is voided.'));
    });

    for (final w in [390.0, 360.0]) {
      testWidgets('on a phone of ${w.round()} every box fits, and Save can be '
          'reached', (t) async {
        final s = await card(t, size: Size(w, 740));
        expect(t.takeException(), isNull);
        await t.ensureVisible(_key('fx-convert-Cost-amount'));
        await t.pumpAndSettle();
        // Wide enough to read a price in it.
        expect(t.getSize(_key('fx-convert-Cost-amount')).width,
            greaterThan(110));
        for (final k in ['fx-convert-Cost-amount', 'fx-convert-Cost-roe']) {
          final r = t.getRect(_key(k));
          expect(r.left >= 0 && r.right <= w, isTrue, reason: '$k $r');
        }
        await type(t, 'fx-convert-Cost-amount', '410');
        await _tap(t, 'posting-entry-save');
        expect(s.calls.single, contains('cost=V1/30750 at SAR 410 x 75'));
        expect(t.takeException(), isNull);
      });
    }
  });

  testWidgets('in the full-screen list, a ticked traveller stays in sight '
      'when an account is chosen for him', (t) async {
    final s = await _open(t, [
      visaRow('1', 'Test Traveller One', back: true),
      visaRow('2', 'Test Traveller Two', back: true),
      visaRow('3', 'Test Traveller Three', back: true)
          .saved(agentId: 'AG2', agentName: 'Test Agent Two'),
    ]);
    await _tap(t, 'posting-view-more');
    Finder there(String text) => find.descendant(
        of: find.ancestor(of: _key('posting-full-page'),
            matching: find.byType(Dialog)), matching: find.text(text));
    await t.tap(there('Test Traveller One'));
    await t.pumpAndSettle();
    await _tap(t, 'posting-full-agent');
    await t.tap(find.text('Test Agent Two').last);
    await t.pumpAndSettle();
    // Theirs, and the one that is about to be given to them.
    expect(there('Test Traveller Three'), findsOneWidget);
    expect(there('Test Traveller One'), findsOneWidget);
    expect(there('Test Traveller Two'), findsNothing);
    await _tap(t, 'posting-full-allocate');
    expect(s.calls.single, 'allocate 1 AG2');
    // He is still ticked, to be posted next. Unticked, only an account's
    // own are listed, as before.
    await _tap(t, 'posting-full-agent');
    await t.tap(find.text('Test Agent One').last);
    await t.pumpAndSettle();
    expect(there('1 selected · PKR 45,000'), findsOneWidget);
    await t.tap(there('Test Traveller One'));
    await t.pumpAndSettle();
    expect(there('No rows in this view.'), findsOneWidget);
  });

  group('the travelling dates in the Post window', () {
    // Typed at an earlier posting: tracking has them, the sheet had none.
    PostingRow own(String id, (String, String) dates) =>
        visaRow(id, 'Test Traveller $id', back: true, dates: dates);
    final none = visaRow('3', 'Test Traveller 3', back: true);
    const feb = ('2027-02-03', '2027-02-17');
    // An empty box opens the calendar on this month.
    String day(int d) => '${'${DateTime.now()}'.substring(0, 8)}$d';
    Future<FakePostingServer> open(WidgetTester t, List<PostingRow> rows) async {
      final s = await _open(t, rows);
      await _tap(t, 'posting-view-unallocated');
      await _tap(t, 'posting-tick-all');
      await _tap(t, 'posting-post');
      await _tap(t, 'post-agent-false');
      await t.tap(find.text('Test Agent Two').last);
      await t.pumpAndSettle();
      return s;
    }

    String note(WidgetTester t) =>
        t.widget<Text>(_key('post-travel-note')).data!;
    final alarm = _key('post-no-dates-alert');

    testWidgets('visas that have dates of their own raise no alarm, and keep '
        'them', (t) async {
      final s = await open(t, [own('1', (_d, _r)), own('2', feb)]);
      expect(alarm, findsNothing);
      expect(note(t), 'The 2 ticked visas have travel dates of their own. '
          'They stay as they are.');
      expect(_key('post-dates-all'), findsNothing);
      await _tap(t, 'post-confirm');
      expect(s.calls.single, isNot(contains('dates=')));
      expect(s.rows['2']!.travelDeparture, feb.$1);
    });

    testWidgets('one of three has none: it says how many, and dates picked '
        'there fill only that one', (t) async {
      final s = await open(t, [own('1', (_d, _r)), own('2', feb), none]);
      expect(alarm, findsOneWidget);
      expect(note(t), '1 of the 3 ticked visas is missing travel dates. It '
          'will show under Missing Travel Dates until dates are added.');
      await _pickDay(t, 'travel-departure', 20);
      await _pickDay(t, 'travel-return', 27);
      expect(alarm, findsNothing);
      expect(note(t), 'Filled in only where a date is missing: 2 of the 3 '
          'ticked visas keep their own.');
      await _tap(t, 'post-confirm');
      expect(s.calls.single, endsWith(' dates=${day(20)}/${day(27)}'));
      expect(s.rows['3']!.travelDeparture, day(20));
      expect(s.rows['1']!.travelDeparture, _d);
    });

    testWidgets('they go on all of them only when the user says so',
        (t) async {
      final s = await open(t, [own('1', (_d, _r)), own('2', feb), none]);
      await _pickDay(t, 'travel-departure', 20);
      await _pickDay(t, 'travel-return', 27);
      expect(find.text('Put them on all 3 ticked visas'), findsOneWidget);
      await _tap(t, 'post-dates-all');
      expect(note(t), startsWith('Saved on each visa posted here'));
      await _tap(t, 'post-confirm');
      expect(s.calls.single, endsWith(' dates=${day(20)}/${day(27)} on every '
          'one: departure and return'));
      expect(s.rows['2']!.travelDeparture, day(20));
    });

    testWidgets('dates they have alike are in the boxes, wherever they were '
        'typed; unchanged, nothing is sent; changed, it goes on each',
        (t) async {
      final both = [
        own('1', (_d, _r)),
        visaRow('2', 'Test Traveller 2', back: true, sheet: (_d, _r)),
      ];
      var s = await open(t, both);
      expect(_inPost('10 Jan 2027'), findsOneWidget);
      expect(alarm, findsNothing);
      expect(note(t), startsWith('Saved on each visa posted here'));
      await _tap(t, 'post-confirm');
      expect(s.calls.single, isNot(contains('dates=')));
      await t.pumpWidget(const SizedBox());
      s = await open(t, both);
      await _pickDay(t, 'travel-departure', 12);
      expect(_key('post-dates-all'), findsNothing);
      await _tap(t, 'post-confirm');
      expect(s.calls.single, endsWith(' dates=2027-01-12/ on every one: '
          'departure'));
      await t.pumpWidget(const SizedBox());
      // Cleared on purpose, they are cleared on each.
      s = await open(t, both);
      await _clear(t, 'travel-departure');
      await _clear(t, 'travel-return');
      expect(alarm, findsOneWidget);
      await _tap(t, 'post-confirm');
      expect(s.calls.single, endsWith(' dates=/ on every one: departure and '
          'return'));
    });

    testWidgets('one date alike and the other missing on one of them: it is '
        'said, and the date alike goes with nothing', (t) async {
      final s = await open(t, [own('1', (_d, _r)), own('2', (_d, ''))]);
      expect(_inPost('10 Jan 2027'), findsOneWidget);
      expect(alarm, findsOneWidget);
      expect(_inPost('DATES INCOMPLETE'), findsOneWidget);
      expect(note(t), '1 of the 2 ticked visas is missing travel dates. It '
          'will show under Missing Travel Dates until dates are added.');
      await _tap(t, 'post-confirm');
      expect(s.calls.single, isNot(contains('dates=')));
    });

    testWidgets('one date picked leaves the other of each visa alone',
        (t) async {
      final s = await open(t, [own('1', ('2026-01-05', '')), none]);
      await _pickDay(t, 'travel-return', 27);
      await _tap(t, 'post-confirm');
      expect(s.calls.single, endsWith(' dates=/${day(27)}'));
    });

    testWidgets('all without dates: the words are the ones staff know',
        (t) async {
      await open(t, [none, visaRow('4', 'Test Traveller 4', back: true)]);
      expect(alarm, findsOneWidget);
      expect(note(t), 'These visas will show under Missing Travel Dates until '
          'dates are added.');
    });

    testWidgets('a visa whose dates could not be saved is named after the '
        'posting', (t) async {
      final s = await open(t, [own('1', ('2099-02-10', '')), none]);
      s.refuseDates['1'] = 'The departure date 10 Feb 2099 is there already. '
          'The return date cannot be before the departure date.';
      await _pickDay(t, 'travel-return', 27);
      await _tap(t, 'post-confirm');
      expect(_said(t), 'Posted: 2 to Test Agent Two on MF-INV-7. Travel dates '
          'not saved for Test Traveller 1: The departure date 10 Feb 2099 is '
          'there already. The return date cannot be before the departure date.');
    });
  });

  group('an entry with the name of a traveller who is invoiced already', () {
    const says = 'Same name as Test Traveller Two on invoice MF-INV-7 (Test '
        'Agent One), but there is no passport to compare and this row has no '
        'agent. Post it only if it is a different person. If it is the same '
        'person, set it aside: MF-INV-7 already bills them.';
    const flagged = StuckRow(id: '2', name: 'Test Traveller Two', passport: '',
        agentName: '', amountPkr: 45000, invoice: 'MF-INV-7', paidPkr: 0,
        invoiceStatus: 'unpaid', reasonCode: 'same-name', notPosted: true,
        reason: says);
    List<PostingRow> rows() => [
          visaRow('1', 'Test Traveller One', back: true),
          visaRow('2', 'Test Traveller Two', back: true, linkCheck: says),
        ];

    testWidgets('has the badge before its other badges, with the reason',
        (t) async {
      await _open(t, rows());
      await _tap(t, 'posting-view-unallocated');
      List<String> badges(String id) => [
            for (final c in t.widgetList<StatusChip>(find.descendant(
                of: _key('posting-row-$id'), matching: find.byType(StatusChip))))
              c.text,
          ];
      expect(badges('1').first, 'Agent not selected');
      expect(badges('2').take(2), ['Check manually', 'Agent not selected']);
      final badge = find.descendant(
          of: _key('posting-row-2'), matching: find.byType(StatusChip)).first;
      expect(t.widget<Tooltip>(find.ancestor(
          of: badge, matching: find.byType(Tooltip)).first).message,
          '$says\nAgent not selected');
    });

    testWidgets('its window says it, also where it can be posted', (t) async {
      await _open(t, rows());
      await _tap(t, 'posting-view-unallocated');
      await _tap(t, 'posting-view-2');
      expect(_inCard(says), findsOneWidget);
      await _tap(t, 'posting-entry-edit');
      expect(_inCard(says), findsOneWidget);
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      await _tap(t, 'posting-view-1');
      expect(find.textContaining('Same name as'), findsNothing);
    });

    testWidgets('the Post window says it on his row', (t) async {
      await _open(t, rows());
      await _tap(t, 'posting-view-unallocated');
      await _tap(t, 'posting-tick-all');
      await _tap(t, 'posting-post');
      expect(t.widget<Text>(_key('post-check-2')).data, says);
      expect(_key('post-check-1'), findsNothing);
    });

    testWidgets('Review lists it apart: nothing is unposted or moved, the '
        'entry and the invoice can be opened', (t) async {
      final s = await _open(t, rows(), before: (s) =>
          s.manual['visa'] = [flagged]);
      expect(find.textContaining('1 Visa row needs a manual check — nothing is '
          'changed for it until a person checks.'), findsOneWidget);
      await _tap(t, 'posting-sync-alert-check');
      expect(find.text('Check manually — not changed by this (1)'),
          findsOneWidget);
      expect(find.textContaining('Nothing is unposted or moved for these Visa '
          'rows here.'), findsOneWidget);
      expect(find.text('Why here: $says'), findsOneWidget);
      // He is not posted anywhere, and the card does not say he is.
      expect(find.text('Not posted · No account chosen'), findsOneWidget);
      expect(find.textContaining('Posted to no account'), findsNothing);
      expect(find.textContaining('Need a manual check'), findsNothing);
      expect(_key('manual-open-2'), findsOneWidget);
      expect(_key('manual-invoice-2'), findsOneWidget);
      for (final k in ['confirm', 'unpost', 'line-of']) {
        expect(_key('manual-$k-2'), findsNothing, reason: k);
      }
      // Somebody else: posted from here, it leaves the card.
      await _tap(t, 'manual-open-2');
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      s.manual['visa'] = const [];
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['allocate 2 AG2', 'post 2 AG2 rates={}']);
      expect(find.text('All sorted out'), findsOneWidget);
    });
  });

  group("the times are on this computer's clock", () {
    testWidgets('in the entry, the reversed postings, the last import and the '
        'posting reference', (t) async {
      final row = visaRow('1', 'Test Traveller One', dates: (_d, _r));
      await _open(t, [row], before: (s) {
        s.batches = const [
          PostingBatch('visas.xlsx', 'Test Visa Desk',
              '2026-12-20T20:30:00.000Z', 1, 1, 0, 0),
        ];
        s.reversals = const [
          PostingReversal('MF-INV-1', 'Test Agent One', 1, 45000,
              'Test Accounts', '2026-12-20T21:10:00.000Z', 'wrong agent'),
        ];
      });
      _onThisClock(t.widget<Text>(_key('posting-history')).data!,
          lahore: contains('visas.xlsx, 21 Dec 2026 by Test Visa Desk'),
          utc: contains('visas.xlsx, 20 Dec 2026 by Test Visa Desk'));
      await _tap(t, 'posting-reversals');
      _onThisClock(
          t.widget<Text>(find.textContaining('Reason: wrong agent')).data!,
          lahore: '21 Dec, 02:10 by Test Accounts. Reason: wrong agent',
          utc: '20 Dec, 21:10 by Test Accounts. Reason: wrong agent');
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      await _tap(t, 'posting-view-posted');
      expect([
        for (final x in t.widgetList<Tooltip>(find.descendant(
            of: _key('posting-row-1'), matching: find.byType(Tooltip))))
          x.message ?? '',
      ], contains(startsWith('Posted 20 Dec 2026 by Test Accounts')));
      await _tap(t, 'posting-view-1');
      // Posted at 09:00 and imported at 08:00, UTC.
      String says(String who) =>
          t.widget<Text>(find.textContaining('$who · ').last).data!;
      _onThisClock(says('Test Accounts'),
          lahore: 'Test Accounts · 20 Dec, 14:00',
          utc: 'Test Accounts · 20 Dec, 09:00');
      _onThisClock(says('Test Visa Desk'),
          lahore: 'Test Visa Desk · 20 Dec, 13:00',
          utc: 'Test Visa Desk · 20 Dec, 08:00');
    });

    test('no time is cut out of the stored text', () {
      final screen = File('lib/features/admin/service_posting_screen.dart')
          .readAsStringSync();
      expect(screen, isNot(contains('substring(11, 16)')));
      expect(screen, isNot(contains('substring(0, 10)')));
      expect(screen, isNot(contains('No money moves')));
    });
  });

  group('an entry that was set aside', () {
    testWidgets('is not counted or listed among those that came back', (t) async {
      await _open(t, [
        visaRow('1', 'Test Traveller One', back: true),
        visaRow('2', 'Test Traveller Two', back: true, aside: true),
      ]);
      expect(find.textContaining('1 Visa row taken off an invoice or agent '
          'account came back Unposted'), findsOneWidget);
      await _tap(t, 'posting-sync-alert-view');
      expect(find.text('1 Visa row back to Unposted'), findsOneWidget);
      expect(_key('returned-row-2'), findsNothing);
    });

    testWidgets('is taken back in when it is saved, and never posted by that',
        (t) async {
      final s = await _open(t,
          [visaRow('2', 'Test Traveller Two', back: true, aside: true)]);
      await _tap(t, 'posting-view-failed');
      await _tap(t, 'posting-view-2');
      expect(find.textContaining('Set aside: it is not posted.'), findsOneWidget);
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      expect(find.textContaining('Set aside: it is not posted. Saving takes it '
          'back into the Unposted list and does not post it.'), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.text('Save & post to account'), findsNothing);
      await _tap(t, 'posting-entry-save');
      expect(s.calls, ['update 2 {}', 'allocate 2 AG2']);
      expect(_said(t), 'Saved. Test Traveller Two is back in the Unposted list; '
          'it was not posted.');
      expect(s.rows['2']!.posted, isFalse);
    });
  });

  group('the reason a save was refused', () {
    const why = 'Vendor bill MF-INV-1-COST-1 is paid (MF-PV-261225-0001, '
        'PKR 30,000), so its cost cannot be changed here. Nothing was saved. '
        'To save your other changes, leave the vendor and the cost as they are.';

    for (final keyboard in [0.0, 336.0]) {
      testWidgets('is in sight on a phone wherever the form is scrolled to'
          '${keyboard > 0 ? ', with the keyboard open' : ''}', (t) async {
        await _open(t, [visaRow('1', 'Test Traveller One', cost: 30000)],
            before: (s) => s.refuseEdit = why);
        // The list itself is for a wide window here; the card is what is
        // looked at.
        await _tap(t, 'posting-view-posted');
        await _tap(t, 'posting-view-1');
        await _tap(t, 'posting-entry-edit');
        t.view.physicalSize = const Size(390, 844);
        t.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await t.pumpAndSettle();
        await t.ensureVisible(_key('posting-entry-cost'));
        await t.enterText(_key('posting-entry-cost'), '31000');
        await t.pumpAndSettle();
        await t.tap(_key('posting-entry-save'));
        await t.pumpAndSettle();
        final line = t.getRect(_key('posting-entry-error'));
        final save = t.getRect(_key('posting-entry-save'));
        expect(line.top, greaterThan(0));
        expect(line.bottom, lessThanOrEqualTo(save.top));
        // Really there to be read, not clipped off by the form.
        expect(_key('posting-entry-error').hitTestable(), findsOneWidget);
      });
    }
  });

  testWidgets('the green message can be read at night', (t) async {
    consoleBrightness.value = true;
    addTearDown(() => consoleBrightness.value = false);
    await _open(t, [visaRow('1', 'Test Traveller One')],
        theme: ConsolePalette.night);
    await _editRow(t, '1');
    await t.enterText(_key('posting-entry-salePkr'), '52000');
    await _tap(t, 'posting-entry-save');
    final bar = t.widget<SnackBar>(find.byType(SnackBar));
    final text = find.descendant(
        of: find.byType(SnackBar), matching: find.textContaining('Saved: '));
    final ink = t.renderObject<RenderParagraph>(find.descendant(
        of: text, matching: find.byType(RichText))).text.style!.color!;
    final a = ink.computeLuminance(), b = bar.backgroundColor!.computeLuminance();
    final ratio = (math.max(a, b) + .05) / (math.min(a, b) + .05);
    expect(ratio, greaterThan(4.5));
  });

  testWidgets('a save that breaks does not lock the window', (t) async {
    final s = await _open(t, [visaRow('1', 'Test Traveller One', back: true)]);
    await _editRow(t, '1', view: 'unposted');
    await t.enterText(_key('posting-entry-salePkr'), '52000');
    s.breakSave = StateError('nobody expected this');
    await _tap(t, 'posting-entry-save');
    expect(t.takeException(), isStateError);
    expect(find.text('Saving…'), findsNothing);
    expect(_error(t), 'That did not work. Try again.');
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(_key('posting-entry-title'), findsNothing);
  });

  group('the popup of visas without travel dates', () {
    /// See Posted, then down to the travellers of the first invoice:
    /// three on it, and one more on the agent's second.
    Future<FakePostingServer> popup(WidgetTester t,
        {bool canPost = true, bool canSetDates = true}) async {
      final s = await _open(t, [
        for (var i = 1; i <= 3; i++) visaRow('$i', 'Test Traveller $i'),
        visaRow('4', 'Test Traveller 4', invoice: 'MF-INV-2'),
      ], canPost: canPost, canSetDates: canSetDates);
      await t.tap(find.text('See Posted'));
      await t.pumpAndSettle();
      await _tap(t, 'missing-dates-agent-AG1');
      await _tap(t, 'missing-dates-invoice-MF-INV-1');
      return s;
    }

    /// Takes the day the calendar opens on, in the window on top.
    Future<void> today(WidgetTester t, String key) async {
      await t.ensureVisible(_key(key).last);
      await t.pumpAndSettle();
      await t.tap(_key(key).last);
      await t.pumpAndSettle();
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
    }

    Future<void> dates(WidgetTester t, String id, {bool both = true}) async {
      await _tap(t, 'missing-dates-row-$id');
      await _tap(t, 'posting-entry-edit');
      await today(t, 'travel-departure');
      if (both) await today(t, 'travel-return');
      await _tap(t, 'posting-entry-save');
    }

    /// The number on the red alert of the screen behind the popup.
    Finder behind(String n) => find.descendant(
        of: _key('posting-missing-dates-alert'), matching: find.text(n));

    testWidgets('the row leaves as soon as the save is answered, and the '
        'popup says what was saved and how many are left', (t) async {
      final s = await popup(t);
      final boards = s.boards;
      // No list would come any more, however long one waits for it.
      s.holdBoard = Completer<void>();
      await dates(t, '1');
      expect(_key('missing-dates-row-1'), findsNothing);
      expect(find.text('3 posted visas with no travel dates'), findsOneWidget);
      expect(find.descendant(of: _key('missing-dates-saved'),
          matching: find.textContaining('Travel dates saved for Test Traveller 1: ')),
          findsOneWidget);
      expect(find.textContaining('3 posted visas are still without travel dates.'),
          findsOneWidget);
      expect(find.textContaining('The red alert is clear'), findsNothing);
      expect(behind('3'), findsOneWidget, reason: 'the alert drops with it');
      expect(s.boards, boards, reason: 'one date is no reason to read it all');
      await dates(t, '2');
      await dates(t, '3');
      // Nobody left on that invoice: back to the agent's others.
      expect(_key('missing-dates-invoices'), findsOneWidget);
      expect(_key('missing-dates-invoice-MF-INV-1'), findsNothing);
      await _tap(t, 'missing-dates-invoice-MF-INV-2');
      await dates(t, '4');
      expect(find.textContaining('Every posted visa has its travel dates now.'),
          findsOneWidget);
      expect(_key('missing-dates-done'), findsOneWidget);
      s.holdBoard!.complete();
      s.holdBoard = null;
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(_key('posting-missing-dates-alert'), findsNothing);
      expect(s.boards, boards + 1);
    });

    testWidgets('one date is not both: the visa stays, marked incomplete',
        (t) async {
      await popup(t);
      await dates(t, '1', both: false);
      expect(_key('missing-dates-row-1'), findsOneWidget);
      expect(find.descendant(of: _key('missing-dates-row-1'),
          matching: find.text('DATES INCOMPLETE')), findsOneWidget);
      expect(find.textContaining('the return date is still missing'), findsOneWidget);
      expect(find.textContaining('4 posted visas are still without travel dates.'),
          findsOneWidget);
    });

    /// Both dates of the open invoice, as the calendar opens on today.
    Future<void> pickBoth(WidgetTester t) async {
      await today(t, 'travel-departure');
      await today(t, 'travel-return');
    }

    final day = travelDate(ymdOf(DateTime.now()));

    testWidgets('Apply to all: one request, and the words say the dates and '
        'how many are left', (t) async {
      final s = await popup(t);
      final boards = s.boards;
      expect(find.text('Apply to all 3'), findsOneWidget);
      await pickBoth(t);
      await _tap(t, 'missing-dates-apply-all');
      final ymd = ymdOf(DateTime.now());
      expect(s.calls, ['fill 1,2,3 $ymd/$ymd']);
      expect(
          find.text('Saved — travel dates applied to 3 travellers on invoice '
              'MF-INV-1: $day to $day. 1 posted visa is still without travel '
              'dates.'),
          findsOneWidget);
      // Nobody left on that invoice: back to the agent's others.
      expect(_key('missing-dates-invoice-MF-INV-2'), findsOneWidget);
      expect(behind('1'), findsOneWidget, reason: 'the alert drops with it');
      expect(s.boards, boards, reason: 'the answer says what was saved');
      // Another page: what was said belongs to the one that is left.
      await _tap(t, 'missing-dates-back');
      expect(_key('missing-dates-saved'), findsNothing);
      expect(_key('missing-dates-agents'), findsOneWidget);
    });

    testWidgets('nothing moves while it saves, and the dates sent are the '
        'ones that were picked', (t) async {
      final s = await popup(t);
      await pickBoth(t);
      s.holdFill = Completer<void>();
      await t.tap(_key('missing-dates-apply-all'));
      await t.pump();
      expect(find.text('Applying…'), findsOneWidget);
      for (final k in ['travel-departure', 'missing-dates-row-2',
          'missing-dates-back']) {
        await t.tap(_key(k), warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 400));
      }
      await t.tap(find.text('Done'), warnIfMissed: false);
      await t.tapAt(const Offset(4, 4));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(_key('posting-entry-title'), findsNothing);
      expect(_key('missing-dates-dialog'), findsOneWidget);
      expect(t.widget<TextField>(_key('missing-dates-search')).enabled, isFalse);
      expect(_key('missing-dates-row-2'), findsOneWidget);
      s.holdFill!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('applied to 3 travellers'), findsOneWidget);
      expect(s.calls, hasLength(1));
    });

    testWidgets('one date that is there stays: said before, and kept',
        (t) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller 1'),
        visaRow('2', 'Test Traveller 2', dates: ('2026-01-08', '')),
        visaRow('3', 'Test Traveller 3'),
      ]);
      await t.tap(find.text('See Posted'));
      await t.pumpAndSettle();
      await _tap(t, 'missing-dates-agent-AG1');
      await _tap(t, 'missing-dates-invoice-MF-INV-1');
      expect(find.text('1 of 3 already has one date. It stays; only the '
          'missing one is filled.'), findsOneWidget);
      await pickBoth(t);
      // A colleague dates the third one meanwhile.
      s.rows['3'] = s.rows['3']!.saved(dates: (departure: _d, returnDate: _r));
      await _tap(t, 'missing-dates-apply-all');
      expect(s.rows['2']!.travelDeparture, '2026-01-08');
      expect(s.rows['3']!.travelDeparture, _d);
      expect(find.textContaining('applied to 2 travellers'), findsOneWidget);
      expect(find.textContaining('1 had both dates already; it stays.'),
          findsOneWidget);
      expect(_key('missing-dates-done'), findsOneWidget);
    });

    testWidgets('who is refused stays, and is named with the reason once',
        (t) async {
      final s = await popup(t);
      s.refuseDates['2'] = 'This visa is not posted any more.';
      await pickBoth(t);
      await _tap(t, 'missing-dates-apply-all');
      expect(_key('missing-dates-row-1'), findsNothing);
      expect(_key('missing-dates-row-2'), findsOneWidget);
      expect(_key('missing-dates-row-3'), findsNothing);
      expect(find.textContaining('applied to 2 travellers'), findsOneWidget);
      expect(find.text('Not saved for Test Traveller 2: This visa is not '
          'posted any more.'), findsOneWidget);
      // The dates picked are still there, to be tried again.
      s.refuseDates.clear();
      await _tap(t, 'missing-dates-apply-all');
      expect(_key('missing-dates-error'), findsNothing);
      expect(find.textContaining('applied to 1 traveller '), findsOneWidget);
    });

    testWidgets('no answer: nobody leaves the list, and it can be pressed '
        'again', (t) async {
      final s = await popup(t);
      await pickBoth(t);
      s.failFill = 'Could not reach the server. Check your connection and '
          'try again.';
      await _tap(t, 'missing-dates-apply-all');
      expect(t.widget<Text>(_key('missing-dates-error')).data, s.failFill);
      expect(_key('missing-dates-row-1'), findsOneWidget);
      expect(_key('missing-dates-saved'), findsNothing);
      s.failFill = null;
      await _tap(t, 'missing-dates-apply-all');
      expect(find.textContaining('applied to 3 travellers'), findsOneWidget);
    });

    testWidgets('it asks for both dates and sends nothing without them',
        (t) async {
      final s = await popup(t);
      await today(t, 'travel-departure');
      await _tap(t, 'missing-dates-apply-all');
      expect(find.textContaining('Select both the departure and return dates'),
          findsOneWidget);
      expect(s.calls, isEmpty);
    });

    testWidgets('grouped by account, not by its name', (t) async {
      await _open(t, [
        // Renamed since the first of the two was posted.
        visaRow('1', 'Test Traveller 1', agentName: 'Old Test Name'),
        visaRow('2', 'Test Traveller 2', invoice: 'MF-INV-2'),
        // Another agent of the same name, and one number on two accounts.
        visaRow('3', 'Test Traveller 3', agent: 'AG3', agentName: 'Test Agent One',
            invoice: 'MF-INV-2'),
      ], before: (s) => s.agents = const [
        PostingAgent('AG1', 'Test Agent One', code: 'AG-0001'),
        PostingAgent('AG3', 'Test Agent One', code: 'AG-0003'),
      ]);
      await t.tap(find.text('See Posted'));
      await t.pumpAndSettle();
      expect(find.text('AG-0001 · Test Agent One'), findsOneWidget);
      expect(find.text('2 invoices · 2 visas with no travel dates'), findsOneWidget);
      expect(find.text('AG-0003 · Test Agent One'), findsOneWidget);
      expect(find.text('Old Test Name'), findsNothing);
      await _tap(t, 'missing-dates-agent-AG1');
      await _tap(t, 'missing-dates-invoice-MF-INV-2');
      expect(find.text('Apply to all 1'), findsOneWidget);
      expect(_key('missing-dates-row-3'), findsNothing);
    });

    testWidgets('a search shows the travellers it names at once, and in an '
        'invoice the button says for how many it is', (t) async {
      final s = await _open(t, [
        for (var i = 1; i <= 3; i++) visaRow('$i', 'Test Traveller $i'),
        visaRow('4', 'Test Traveller 4', invoice: 'MF-INV-2'),
      ]);
      await t.tap(find.text('See Posted'));
      await t.pumpAndSettle();
      await t.enterText(_key('missing-dates-search'), 'zz0000004');
      await t.pumpAndSettle();
      expect(find.descendant(of: _key('missing-dates-row-4'),
          matching: find.textContaining('Test Agent One · MF-INV-2')),
          findsOneWidget);
      // An agent or an invoice number still finds the groups.
      await t.enterText(_key('missing-dates-search'), 'agent one');
      await t.pumpAndSettle();
      expect(_key('missing-dates-agent-AG1'), findsOneWidget);
      await _tap(t, 'missing-dates-agent-AG1');
      expect(find.text('Showing 4 of 4'), findsOneWidget,
          reason: 'the search is cleared on the next page');
      await _tap(t, 'missing-dates-invoice-MF-INV-1');
      expect(find.text('Showing 3 of 4'), findsOneWidget,
          reason: 'those of the open invoice');
      await t.enterText(_key('missing-dates-search'), 'traveller 3');
      await t.pumpAndSettle();
      expect(find.text('Showing 1 of 4'), findsOneWidget);
      expect(find.text('Apply to these 1 of 3'), findsOneWidget);
      await pickBoth(t);
      await _tap(t, 'missing-dates-apply-all');
      expect(s.calls.single, startsWith('fill 3 '));
    });

    for (final size in const [Size(360, 640), Size(360, 740), Size(390, 664)]) {
      testWidgets('on a phone of ${size.width.toInt()} x '
          '${size.height.toInt()} the page scrolls as one', (t) async {
        final s = await _open(t, [
          for (var i = 1; i <= 12; i++) visaRow('$i', 'Test Traveller $i'),
        ], size: size);
        expect(t.takeException(), isNull);
        await _tap(t, 'posting-missing-dates-alert');
        await t.tap(find.text('See Posted'));
        await t.pumpAndSettle();
        await _tap(t, 'missing-dates-agent-AG1');
        await _tap(t, 'missing-dates-invoice-MF-INV-1');
        expect(t.takeException(), isNull);
        final window = t.getRect(_key('missing-dates-dialog'));
        expect(window.width, size.width);
        final dep = t.getRect(_key('travel-departure'));
        final ret = t.getRect(_key('travel-return'));
        final apply = t.getRect(_key('missing-dates-apply-all'));
        expect(dep.top, ret.top);
        expect(dep.width, closeTo(ret.width, 0.5));
        expect(apply.width, greaterThan(size.width - 70));
        expect(apply.bottom, lessThan(size.height));
        await pickBoth(t);
        expect(t.takeException(), isNull);
        // Down to the last traveller, whose own window opens and closes.
        await t.scrollUntilVisible(_key('missing-dates-row-12'), 200,
            scrollable: find.descendant(of: _key('missing-dates-page'),
                matching: find.byType(Scrollable)).first);
        await dates(t, '12');
        while (t.takeException() != null) {} // the entry's window: part C
        // What was said is on the screen, wherever the list stands.
        final said = t.getRect(_key('missing-dates-saved'));
        expect(said.top >= 0 && said.bottom <= size.height, isTrue,
            reason: '$said');
        s.calls.clear();
        await t.scrollUntilVisible(_key('missing-dates-apply-all'), -200,
            scrollable: find.descendant(of: _key('missing-dates-page'),
                matching: find.byType(Scrollable)).first);
        await _tap(t, 'missing-dates-apply-all');
        expect(s.calls.single, startsWith('fill 1,2,3,'));
        expect(_key('missing-dates-done'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.text('Done'));
        await t.pumpAndSettle();
        expect(_key('missing-dates-dialog'), findsNothing);
        while (t.takeException() != null) {}
      });
    }

    testWidgets('a desk that may set dates has Apply to all, a login that '
        'may not has none', (t) async {
      await popup(t, canPost: false);
      expect(_key('missing-dates-apply-all'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await popup(t, canPost: false, canSetDates: false);
      expect(_key('missing-dates-row-1'), findsOneWidget);
      expect(_key('missing-dates-apply-all'), findsNothing);
      expect(find.textContaining('Apply to all'), findsNothing);
    });

    testWidgets('a list that cannot be read again does not bring it back',
        (t) async {
      final s = await popup(t);
      await _tap(t, 'missing-dates-row-1');
      await _tap(t, 'posting-entry-edit');
      await today(t, 'travel-departure');
      await today(t, 'travel-return');
      // The rate too: this save changes the invoice, so the list is
      // read again, and that fails.
      await t.enterText(_key('posting-entry-salePkr'), '52000');
      s.failBoard = 'Could not reach the server.';
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, startsWith('editPosted 1 '));
      expect(_key('missing-dates-row-1'), findsNothing);
      expect(find.text('3 posted visas with no travel dates'), findsOneWidget);
    });

    testWidgets('a visa whose passenger is back is not counted', (t) async {
      await _open(t, [
        visaRow('1', 'Test Traveller One', returned: '2026-12-01'),
        visaRow('2', 'Test Traveller Two', dates: (_d, _r)),
      ]);
      expect(_key('posting-missing-dates-alert'), findsNothing);
      await _tap(t, 'posting-view-posted');
      expect(_key('posting-no-dates-1'), findsNothing);
      // The list shows the date typed at posting, not an empty box.
      expect(find.text(_d), findsOneWidget);
    });
  });

  group('the popup of rows back to Unposted', () {
    testWidgets('an answer from before the last save is not shown', (t) async {
      final s = await _open(t, [
        visaRow('1', 'Test Traveller One', back: true),
        visaRow('2', 'Test Traveller Two', back: true),
      ]);
      await _tap(t, 'posting-sync-alert-view');
      Future<void> rate(String id, String to) async {
        await _tap(t, 'returned-row-$id');
        await _tap(t, 'posting-entry-edit');
        await t.enterText(_key('posting-entry-salePkr'), to);
        await _tap(t, 'posting-entry-save');
      }

      final slow = s.holdBoard = Completer<void>();
      await rate('1', '51000');
      expect(find.text('PKR 51,000'), findsOneWidget);
      s.holdBoard = null;
      await rate('2', '52000');
      expect(find.text('PKR 52,000'), findsOneWidget);
      // Only now does the first list arrive, read before the second save.
      slow.complete();
      await t.pumpAndSettle();
      expect(find.text('PKR 51,000'), findsOneWidget);
      expect(find.text('PKR 52,000'), findsOneWidget);
    });
  });

  group('another service', () {
    testWidgets('starts with its own counts and its own list', (t) async {
      const visaStuck = StuckRow(id: '1', name: 'Test Traveller One',
          passport: '', agentName: 'Test Agent One', amountPkr: 1,
          invoice: 'MF-INV-1', paidPkr: 0, reason: 'Taken off the invoice');
      final s = await _open(t, [visaRow('1', 'Test Traveller One', dates: (_d, _r))],
          before: (s) => s.stuck['visa'] = [visaStuck]);
      expect(find.textContaining('1 old Visa row still shows Posted'), findsOneWidget);
      // The other service's counts never come: the visa's do not stand in.
      s.holdStuck['hotel'] = Completer<void>();
      await _tap(t, 'posting-service-hotel');
      expect(find.textContaining('row still shows Posted'), findsNothing);
      expect(_key('posting-sync-alert'), findsNothing);
    });

    testWidgets('a slow list of the service just left is dropped', (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', dates: (_d, _r))],
          before: (s) => s.hotels = [visaRow('9', 'Test Guest Nine')]);
      await _tap(t, 'posting-service-hotel');
      expect(find.text('Test Guest Nine'), findsOneWidget);
      final slow = s.holdBoard = Completer<void>();
      await t.tap(_key('posting-service-visa'));
      await t.pump();
      s.holdBoard = null;
      await t.tap(_key('posting-service-hotel'));
      await t.pumpAndSettle();
      slow.complete();
      await t.pumpAndSettle();
      expect(find.text('Test Guest Nine'), findsOneWidget);
      expect(find.text('Test Traveller One'), findsNothing);
    });

    testWidgets('one that cannot be read says so, and shows no other rows',
        (t) async {
      final s = await _open(t, [visaRow('1', 'Test Traveller One', dates: (_d, _r))]);
      s.failBoard = 'Could not reach the server.';
      await _tap(t, 'posting-service-hotel');
      expect(_key('posting-error'), findsOneWidget);
      expect(find.text('Test Traveller One'), findsNothing);
      // Every service is still there to go back to.
      expect(_key('posting-service-visa'), findsOneWidget);
      expect(_key('posting-service-ticket'), findsNothing);
    });
  });

  group('the manual check', () {
    const held = StuckRow(id: '1', name: 'Test Traveller One',
        passport: 'ZZ0000001', agentName: 'Test Agent One', amountPkr: 45000,
        invoice: 'MF-INV-1', paidPkr: 0, needsAccounts: true,
        reason: 'Taken off the invoice. Vendor bill MF-INV-1-COST-1 is paid '
            '(MF-PV-261225-0001, PKR 30,000).');
    const check = StuckRow(id: '2', name: 'Test Traveller Two',
        passport: 'ZZ0000002', agentName: 'Test Agent One', amountPkr: 45000,
        invoice: 'MF-INV-1', paidPkr: 0, invoiceStatus: 'unpaid',
        reasonCode: 'no-line-match',
        reason: 'Posted to Test Agent One on invoice MF-INV-1, but no line on '
            "that invoice carries this traveller's name or passport.",
        bill: 'MF-INV-1-COST-2', billPkr: 30000, vendorName: 'Test Vendor One',
        openLines: [_second, _group]);
    const stuck2 = StuckRow(id: '3', name: 'Test Traveller Three', passport: '',
        agentName: 'Test Agent One', amountPkr: 45000, invoice: 'MF-INV-9',
        paidPkr: 0, reason: 'Posted to Test Agent One.');
    const stuck = StuckRow(id: '3', name: 'Test Traveller Three',
        passport: 'ZZ0000003', agentName: 'Test Agent One', amountPkr: 45000,
        invoice: 'MF-INV-1', paidPkr: 9000, reason: 'Taken off the invoice',
        bill: 'MF-INV-1-COST-3', billPkr: 30000);
    List<PostingRow> rows() => [
          for (final (i, n) in ['One', 'Two', 'Three'].indexed)
            visaRow('${i + 1}', 'Test Traveller $n', dates: (_d, _r)),
        ];

    testWidgets('a held row alone still brings the notice, and nothing in the '
        'card can move it', (t) async {
      await _open(t, rows(), before: (s) => s.manual['visa'] = [held]);
      expect(find.textContaining('1 Visa row needs Accounts: the vendor bill is '
          'paid or in a closed month.'), findsOneWidget);
      expect(find.textContaining('a manual check'), findsNothing);
      await _tap(t, 'posting-sync-alert-check');
      expect(find.text('Needs Accounts — not changed by this (1)'), findsOneWidget);
      expect(find.textContaining('is paid (MF-PV-261225-0001, PKR 30,000)'),
          findsOneWidget);
      expect(_key('manual-open-1'), findsOneWidget);
      expect(_key('manual-confirm-1'), findsNothing);
      expect(_key('manual-unpost-1'), findsNothing);
      expect(_key('posting-stuck-approve'), findsNothing);
    });

    testWidgets('three kinds stand apart, and what putting back does is said '
        'with the vendor bill', (t) async {
      await _open(t, rows(), before: (s) {
        s.stuck['visa'] = [stuck];
        s.manual['visa'] = [held, check];
      });
      expect(find.textContaining('1 Visa row needs Accounts: '), findsOneWidget);
      expect(find.textContaining('1 Visa row needs a manual check'), findsOneWidget);
      await _tap(t, 'posting-sync-alert-check');
      double top(String text) => t.getTopLeft(find.textContaining(text)).dy;
      expect(top('Need a manual check (1)') < top('Needs Accounts —'), isTrue);
      expect(top('Needs Accounts —') < top('Taken off their invoice, still'), isTrue);
      expect(find.textContaining("A row's vendor bill, if it has one, is "
          'cancelled; it is raised again when the row is posted again.'),
          findsOneWidget);
      expect(find.textContaining('The vendor bill named on the row is '
          'cancelled; it is raised again when the row is posted again.'),
          findsOneWidget);
      // Which bill, before anybody presses.
      expect(find.text('Has vendor bill MF-INV-1-COST-2 of PKR 30,000 for Test '
          'Vendor One.'), findsOneWidget);
      expect(find.text('Has vendor bill MF-INV-1-COST-3 of PKR 30,000.'),
          findsOneWidget);
      expect(find.textContaining('does not move that receipt.'), findsOneWidget);
      expect(find.textContaining('No money moves'), findsNothing);
    });

    testWidgets('"back to Unposted" names the lines that may still charge him '
        'before anything is sent', (t) async {
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [check]);
      await _tap(t, 'posting-sync-alert-check');
      await _tap(t, 'manual-unpost-2');
      String says(String key) => t.widget<Text>(_key(key)).data!;
      expect(find.text('Is Test Traveller Two still on MF-INV-1?'), findsOneWidget);
      expect(says('manual-line-text'), 'These lines are still on the invoice, '
          'charged to Test Agent One, and no entry is matched to them:');
      Finder on(int line, String text) => find.descendant(
          of: _key('manual-line-$line'), matching: find.text(text));
      expect(on(1, 'Umrah visas, second group'), findsOneWidget);
      expect(on(1, 'PKR 52,000'), findsOneWidget);
      expect(on(2, 'PKR 135,000 · not a line for one entry'), findsOneWidget);
      expect(_key('manual-line-his-1'), findsOneWidget);
      expect(_key('manual-line-his-2'), findsNothing);
      expect(says('manual-back-text'), 'If one of them is Test Traveller Two, do '
          'not put the entry back, or the traveller is charged twice: say which '
          'line is his and change the account in the entry, or take the line off '
          'the invoice. If you put it back, vendor bill MF-INV-1-COST-2 of PKR '
          '30,000 for Test Vendor One is cancelled.');
      expect(s.calls, isEmpty);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(s.calls, isEmpty);
      expect(_key('manual-row-2'), findsOneWidget);
      await _tap(t, 'manual-unpost-2');
      await _tap(t, 'manual-not-on-yes');
      expect(s.calls, ['unpost 2 on MF-INV-1, not on it']);
      expect(_key('manual-row-2'), findsNothing);
      expect(find.textContaining('Saved — Test Traveller Two is back to '
          'Unposted'), findsOneWidget);
      expect(find.text('All sorted out'), findsOneWidget);
    });

    testWidgets('"Open entry" there opens it, a move is saved, and the card '
        'asks again what is left', (t) async {
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [check]);
      await _tap(t, 'posting-sync-alert-check');
      await _tap(t, 'manual-unpost-2');
      await _tap(t, 'manual-not-on-open');
      expect(_key('posting-entry-title'), findsOneWidget);
      await _tap(t, 'posting-entry-edit');
      await _account(t, 'Test Agent Two');
      // On the other account now, so nothing is left to check.
      s.manual = {};
      await _tap(t, 'posting-entry-save');
      expect(s.calls.single, startsWith('editPosted 2 agent=AG2'));
      expect(_key('manual-row-2'), findsNothing);
      expect(find.descendant(of: _key('manual-check-done'),
          matching: find.textContaining('Moved to Test Agent Two')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a refusal is said, and the card shows what is so now',
        (t) async {
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [check]);
      await _tap(t, 'posting-sync-alert-check');
      s.refuseResolve = 'Vendor bill MF-INV-1-COST-2 is paid (MF-PV-1, PKR '
          '30,000). Nothing was changed: Accounts decides what happens to that '
          'vendor bill first.';
      s.manual['visa'] = [held];
      await _tap(t, 'manual-confirm-2');
      expect(find.descendant(of: _key('manual-check-error'),
          matching: find.text(s.refuseResolve!)), findsOneWidget);
      expect(_key('manual-row-2'), findsNothing);
      expect(_key('manual-row-1'), findsOneWidget);
    });

    testWidgets('"This line is his": the entry gets its line and its amount, and '
        'leaves the card', (t) async {
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [check]);
      await _tap(t, 'posting-sync-alert-check');
      await _tap(t, 'manual-line-of-2');
      expect(find.text("Which line of MF-INV-1 is Test Traveller Two's?"), findsOneWidget);
      expect(t.widget<Text>(_key('manual-line-text')).data, 'No entry is '
          'matched to these lines. The entry will get the amount of the line '
          'you choose. You can correct it afterwards.');
      // This question puts nothing back.
      expect(_key('manual-not-on-yes'), findsNothing);
      await _tap(t, 'manual-line-his-1');
      expect(s.calls, ['line 2 on MF-INV-1, line 1 Umrah visas, second group']);
      expect(_key('manual-row-2'), findsNothing);
      expect(find.textContaining('Saved — "Umrah visas, second group" on MF-INV-1 is '
          "Test Traveller Two's line. The entry takes its amount: PKR 52,000 instead "
          'of PKR 45,000.'), findsOneWidget);
    });

    testWidgets('it can be said in the question before "back to Unposted" as well',
        (t) async {
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [check]);
      await _tap(t, 'posting-sync-alert-check');
      await _tap(t, 'manual-unpost-2');
      await _tap(t, 'manual-line-his-1');
      expect(s.calls, ['line 2 on MF-INV-1, line 1 Umrah visas, second group']);
    });

    testWidgets('two lines carry his name: both are shown so; a row with no line '
        'to choose is not asked', (t) async {
      const two = StuckRow(id: '2', name: 'Test Traveller Two', passport: '',
          agentName: 'Test Agent One', amountPkr: 45000, invoice: 'MF-INV-1',
          paidPkr: 0, reasonCode: 'named-not-certain', reason: 'Posted to Test '
              'Agent One on invoice MF-INV-1. More than one line there carries '
              "this traveller's name or passport.",
          openLines: [
            (line: 0, title: 'Umrah visa for Test Traveller Two', amountPkr: 45000,
                single: true, named: true),
            (line: 3, title: 'Second visa for Test Traveller Two', amountPkr: 45000,
                single: true, named: true),
          ]);
      const none = StuckRow(id: '3', name: 'Test Traveller Three', passport: '',
          agentName: 'Test Agent One', amountPkr: 45000, invoice: 'MF-INV-2',
          paidPkr: 0, reasonCode: 'invoice-missing',
          reason: 'Invoice MF-INV-2 was not found in the system.');
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [two, none]);
      await _tap(t, 'posting-sync-alert-check');
      expect(find.textContaining('More than one line there carries'), findsOneWidget);
      await _tap(t, 'manual-line-of-2');
      expect(find.text('PKR 45,000 · carries his name'), findsNWidgets(2));
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(_key('manual-line-of-3'), findsNothing);
      expect(_key('manual-invoice-3'), findsNothing);
      await _tap(t, 'manual-unpost-3');
      expect(s.calls, ['unpost 3 on MF-INV-2']);
    });

    testWidgets('a bill Accounts has to decide about is said on the row, before '
        'anybody presses', (t) async {
      const paid = StuckRow(id: '2', name: 'Test Traveller Two', passport: '',
          agentName: 'Test Agent One', amountPkr: 45000, invoice: 'MF-INV-1',
          paidPkr: 0, reason: 'Posted to Test Agent One.', bill: 'MF-INV-1-COST-2',
          billPkr: 30000, billHold: 'Vendor bill MF-INV-1-COST-2 is paid '
              '(MF-PV-261225-0001, PKR 30,000)');
      await _open(t, rows(), before: (s) => s.manual['visa'] = [paid]);
      await _tap(t, 'posting-sync-alert-check');
      expect(find.text('Vendor bill MF-INV-1-COST-2 is paid (MF-PV-261225-0001, '
          'PKR 30,000): the row cannot go back to Unposted before Accounts has '
          'decided about that bill.'), findsOneWidget);
      expect(_key('manual-confirm-2'), findsOneWidget);
    });

    testWidgets('while an answer is on its way the card stays open and nothing '
        'else can be pressed', (t) async {
      final s = await _open(t, rows(), before: (s) {
        s.manual['visa'] = [check];
        s.stuck['visa'] = [stuck];
      });
      await _tap(t, 'posting-sync-alert-check');
      final wait = s.holdResolve = Completer<void>();
      await t.tap(_key('manual-confirm-2'));
      await t.pump();
      bool enabled(String key) => t.widget<ButtonStyleButton>(_key(key)).enabled;
      expect([for (final k in ['manual-open-3', 'manual-unpost-3', 'manual-invoice-3',
          'manual-unpost-2', 'posting-stuck-approve']) enabled(k)], everyElement(isFalse));
      await t.tapAt(const Offset(5, 5)); // beside the window
      await t.pump();
      await t.tap(find.descendant(of: _key('manual-check-dialog'),
          matching: find.text('Close')), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 400));
      expect(_key('manual-check-dialog'), findsOneWidget);
      wait.complete();
      await t.pumpAndSettle();
      expect(_key('manual-row-2'), findsNothing);
      expect(enabled('manual-unpost-3'), isTrue);
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(_key('manual-check-dialog'), findsNothing);
    });

    testWidgets('the red line goes when the next answer is good', (t) async {
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [check]);
      await _tap(t, 'posting-sync-alert-check');
      s.refuseResolve = 'Another entry was confirmed as posted on the only line left.';
      await _tap(t, 'manual-confirm-2');
      expect(_key('manual-check-error'), findsOneWidget);
      expect(_key('manual-check-done'), findsNothing);
      s.refuseResolve = null;
      await _tap(t, 'manual-confirm-2');
      expect(_key('manual-check-error'), findsNothing);
      expect(_key('manual-check-done'), findsOneWidget);
    });

    testWidgets('looked at and closed, the list is not read again; after an '
        'answer it is', (t) async {
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [check]);
      final before = s.boards;
      await _tap(t, 'posting-sync-alert-check');
      await t.tap(find.descendant(of: _key('manual-check-dialog'),
          matching: find.text('Close')));
      await t.pumpAndSettle();
      expect(s.boards, before);
      await _tap(t, 'posting-sync-alert-check');
      await _tap(t, 'manual-confirm-2');
      expect(s.boards, before);
      await t.tap(find.descendant(of: _key('manual-check-dialog'),
          matching: find.text('Close')));
      await t.pumpAndSettle();
      expect(s.boards, before + 1);
      expect(_key('posting-sync-alert'), findsNothing);
    });

    testWidgets('one of two on an invoice is answered: the other is asked about '
        'again', (t) async {
      const other = StuckRow(id: '3', name: 'Test Traveller Three', passport: '',
          agentName: 'Test Agent One', amountPkr: 45000, invoice: 'MF-INV-1',
          paidPkr: 0, reason: 'Posted to Test Agent One.', openLines: [_second]);
      final s = await _open(t, rows(), before: (s) => s.manual['visa'] = [check, other]);
      await _tap(t, 'posting-sync-alert-check');
      // With the line given to Two, Three is on no line any more.
      s.stuck['visa'] = [stuck];
      s.manual['visa'] = [check];
      await _tap(t, 'manual-line-of-2');
      await _tap(t, 'manual-line-his-1');
      expect(find.textContaining('Need a manual check'), findsNothing);
      expect(find.text('Taken off their invoice, still showing the old account (1)'),
          findsOneWidget);
    });

    testWidgets('"Open invoice" opens it in the invoice editor; one that is not '
        'there is said', (t) async {
      final doc = InvoiceDoc(id: 'MF-INV-1', kind: 'invoice', number: 'MF-INV-1',
          customerName: 'Test Agent One', phone: '', dept: 'visas',
          partyType: 'b2b', items: const [
            InvoiceItem(title: 'Umrah visas, second group', unitPkr: 52000),
          ]);
      await _open(t, rows(), invoices: [doc],
          before: (s) => s.manual['visa'] = [check, stuck2]);
      await _tap(t, 'posting-sync-alert-check');
      await _tap(t, 'manual-invoice-3');
      expect(find.descendant(of: _key('manual-check-error'),
          matching: find.text('Invoice MF-INV-9 was not found.')), findsOneWidget);
      await _tap(t, 'manual-invoice-2');
      expect(find.text('Save invoice'), findsOneWidget);
      expect(find.textContaining('MF-INV-1'), findsWidgets);
      expect(ProviderScope.containerOf(t.element(find.text('Save invoice')))
          .read(finTxnsProvider).hasValue, isTrue,
          reason: 'a vendor cost typed there is posted against the ledger');
    });

    testWidgets('"Open invoice" waits for the invoices, which this screen does '
        'not show, and says when they do not come', (t) async {
      final late = StreamController<List<InvoiceDoc>>();
      addTearDown(late.close);
      await _open(t, rows(), invoiceList: late.stream,
          before: (s) => s.manual['visa'] = [check]);
      await _tap(t, 'posting-sync-alert-check');
      await _tap(t, 'manual-invoice-2');
      expect(find.text('Save invoice'), findsNothing);
      expect(find.textContaining('was not found'), findsNothing);
      expect(t.widget<ButtonStyleButton>(_key('manual-unpost-2')).enabled,
          isFalse, reason: 'nothing else is pressed meanwhile');
      late.addError(StateError('no connection'));
      await t.pumpAndSettle();
      expect(t.takeException(), isStateError);
      expect(find.descendant(of: _key('manual-check-error'),
          matching: find.text('That did not work. Try again.')), findsOneWidget);
    });

    for (final (w, h) in [(360.0, 640.0), (390.0, 664.0)]) {
      testWidgets('on a phone of ${w.round()} x ${h.round()} it takes the whole '
          'screen, and every button can be reached', (t) async {
        final s = await _open(t, rows(), size: Size(w, h), before: (s) {
          s.manual['visa'] = [check, held];
          s.stuck['visa'] = [stuck];
        });
        await _tap(t, 'posting-sync-alert');
        await _tap(t, 'posting-sync-alert-check');
        expect(t.takeException(), isNull);
        final window = t.getRect(find.descendant(of: _key('manual-check-dialog'),
            matching: find.byType(Material)).first);
        expect(window, Rect.fromLTWH(0, 0, w, h));
        // The help is there once, and scrolls away with the rows.
        expect(find.textContaining('Each row says why it is here'), findsOneWidget);
        await t.scrollUntilVisible(_key('manual-unpost-2'), 120,
            scrollable: find.descendant(of: _key('manual-check-list'),
                matching: find.byType(Scrollable)).first);
        await _tap(t, 'manual-unpost-2');
        expect(t.takeException(), isNull);
        final yes = t.getRect(_key('manual-not-on-yes'));
        expect(yes.left >= 0 && yes.right <= w && yes.bottom <= h, isTrue,
            reason: '$yes');
        await _tap(t, 'manual-not-on-yes');
        expect(s.calls, ['unpost 2 on MF-INV-1, not on it']);
        expect(t.takeException(), isNull);
        // What was said is on the screen, wherever the list stands.
        final said = t.getRect(_key('manual-check-done'));
        expect(said.top >= 0 && said.bottom <= h, isTrue, reason: '$said');
        s.refuseResolve = 'Vendor bill MF-INV-1-COST-3 is paid.';
        await t.scrollUntilVisible(_key('manual-unpost-3'), 120,
            scrollable: find.descendant(of: _key('manual-check-list'),
                matching: find.byType(Scrollable)).first);
        await _tap(t, 'manual-unpost-3');
        final why = t.getRect(_key('manual-check-error'));
        expect(why.top >= 0 && why.bottom <= h, isTrue, reason: '$why');
      });
    }

    testWidgets('the notice tells who put a row back: nobody, or a person',
        (t) async {
      await _open(t, [
        visaRow('1', 'Test Traveller One', back: true),
        visaRow('2', 'Test Traveller Two', back: true, putBack: true),
        visaRow('3', 'Test Traveller Three', dates: (_d, _r)),
      ]);
      expect(find.textContaining('1 Visa row taken off an invoice or agent account '
          'came back Unposted by itself, and 1 was put back by a person — ready '
          'to post to the right account.'), findsOneWidget);
      await _tap(t, 'posting-sync-alert-view');
      expect(find.text('2 Visa rows back to Unposted'), findsOneWidget);
      expect(find.textContaining('so they came back by themselves, or put back by '
          'a person.'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await _open(t, [visaRow('1', 'Test Traveller One', back: true, putBack: true),
        visaRow('2', 'Test Traveller Two', back: true, putBack: true)]);
      expect(find.textContaining('2 Visa rows were put back to Unposted by a person '
          '— ready to post to the right account.'), findsOneWidget);
      expect(find.textContaining('themselves'), findsNothing);
    });

    testWidgets('the rows taken off are put back together', (t) async {
      final s = await _open(t, rows(), before: (s) {
        s.stuck['visa'] = [stuck];
        s.manual['visa'] = [held];
      });
      await _tap(t, 'posting-sync-alert-check');
      await _tap(t, 'posting-stuck-approve');
      expect(s.calls, ['put back 3']);
      expect(find.text('Saved — 1 row back to Unposted, amounts kept. 1 left to '
          'check.'), findsOneWidget);
      expect(_key('manual-row-1'), findsOneWidget);
    });
  });
}
