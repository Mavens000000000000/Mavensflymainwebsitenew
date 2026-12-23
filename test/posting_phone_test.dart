// The Posting Center on a phone (Release 4, part C): the notices keep to
// a readable height, a visa without travel dates is read line by line,
// and the Post window has its list and its Post button. Under 700 px
// only: a laptop keeps the layout it has.
//
// Every name, passport and account here is made up.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';
import 'package:mavensfly/features/admin/widgets/missing_travel_dates_alert.dart';

import 'support/fake_posting_server.dart';
import 'support/test_output.dart';

const _d = '2027-01-10', _r = '2027-01-25';
const _phones = [Size(390, 844), Size(360, 740)];

Finder _key(String k) => find.byKey(ValueKey(k));

Future<FakePostingServer> _show(WidgetTester t, Size size, Widget child,
    {List<PostingRow> rows = const [],
    void Function(FakePostingServer)? before}) async {
  await t.runAsync(loadConsoleFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final s = FakePostingServer({for (final r in rows) r.id: r});
  before?.call(s);
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(s),
      visaTravelApiProvider.overrideWithValue(s),
      fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
    ],
    child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: child)),
  ));
  await t.pumpAndSettle();
  return s;
}

Future<void> _tap(WidgetTester t, String k) async {
  await t.ensureVisible(_key(k).last);
  await t.pumpAndSettle();
  await t.tap(_key(k).last);
  await t.pumpAndSettle();
}

/// [f] stands whole inside a screen of [size].
void _inside(WidgetTester t, Finder f, Size size, {bool upright = true}) {
  final r = t.getRect(f);
  expect(r.left >= 0 && r.right <= size.width, isTrue, reason: '$f $r');
  if (upright) {
    expect(r.top >= 0 && r.bottom <= size.height, isTrue, reason: '$f $r');
  }
}

void main() {
  for (final size in _phones) {
    final w = '${size.width.toInt()} x ${size.height.toInt()}';

    group('$w: the red banner', () {
      for (final (label, message, compact) in const [
        ('See Posted', 'posted visas have NO TRAVEL DATES — click a traveller '
            'and add the dates in Edit.', true),
        ('See Missing Travel Dates', 'posted visas have NO TRAVEL DATES — open '
            'the row and add the travelling dates.', false),
      ]) {
        testWidgets('"$label" stands under its sentence', (t) async {
          await _show(t, size, ListView(padding: const EdgeInsets.all(16),
              children: [
                MissingTravelDatesBanner(key: const ValueKey('banner'),
                    count: 112, message: message, compact: compact,
                    actionLabel: label, onAction: () {}),
              ]));
          expect(t.takeException(), isNull);
          expect(t.getSize(_key('banner')).height, lessThan(180));
          final says = t.getRect(find.text(message));
          expect(says.width, greaterThan(180));
          final button = find.widgetWithText(FilledButton, label);
          expect(t.getRect(button).top, greaterThanOrEqualTo(says.bottom));
          _inside(t, button, size);
        });
      }
    });

    testWidgets('$w: the amber notice is read across, with its buttons under it',
        (t) async {
      const held = StuckRow(id: '3', name: 'Test Traveller Three', passport: '',
          agentName: 'Test Agent One', amountPkr: 45000, invoice: 'MF-INV-1',
          paidPkr: 0, needsAccounts: true, reason: 'Taken off the invoice.');
      await _show(t, size, const ServicePostingScreen(), rows: [
        visaRow('1', 'Test Traveller One', back: true, dates: (_d, _r)),
        visaRow('2', 'Test Traveller Two', back: true, putBack: true),
        visaRow('3', 'Test Traveller Three', dates: (_d, _r)),
      ], before: (s) => s.manual['visa'] = [held]);
      expect(t.takeException(), isNull);
      // One line until it is pressed.
      expect(t.getSize(_key('posting-sync-alert')).height, lessThan(50));
      expect(find.text('1 came back · 1 put back · 1 for Accounts'),
          findsOneWidget);
      await _tap(t, 'posting-sync-alert');
      expect(t.getSize(_key('posting-sync-alert')).height, lessThan(300));
      final says = t.getRect(find.textContaining('1 Visa row taken off'));
      expect(says.width, greaterThan(240));
      for (final k in ['posting-sync-alert-view', 'posting-sync-alert-check']) {
        expect(t.getRect(_key(k)).top, greaterThanOrEqualTo(says.bottom));
        _inside(t, _key(k), size, upright: false);
      }
      await _tap(t, 'posting-sync-alert-view');
      expect(_key('returned-count'), findsOneWidget);
    });

    testWidgets('$w: the list has the row number, the name and the passport in '
        'one piece; the rest is a swipe to the right', (t) async {
      await _show(t, size, const ServicePostingScreen(), rows: [
        for (final i in [8, 9]) visaRow('$i', 'Test Traveller $i',
            dates: (_d, _r)),
        visaRow('3', 'Test Traveller 3', back: true,
            linkCheck: 'Same name as Test Traveller 3 on invoice MF-INV-7.'),
      ]);
      await _tap(t, 'posting-view-posted');
      bool whole(Finder f) =>
          !t.renderObject<RenderParagraph>(f).didExceedMaxLines;
      for (final text in ['Row', 'Passport number', 'Test Traveller 8',
          'ZZ0000008', 'Test Agent One']) {
        expect(whole(find.text(text).first), isTrue, reason: text);
      }
      // A badge is read whole too, before the next column begins.
      await _tap(t, 'posting-view-unallocated');
      final badge = find.byWidgetPredicate(
          (w) => w is StatusChip && w.text == 'Check manually');
      expect(t.getRect(badge.first).right,
          lessThan(t.getRect(find.text('Status')).left));
      await _tap(t, 'posting-view-posted');
      final open = _key('posting-view-8');
      expect(t.getRect(open).left, greaterThan(size.width));
      await t.ensureVisible(open);
      await t.pumpAndSettle();
      _inside(t, open, size);
      await t.tap(open);
      await t.pumpAndSettle();
      expect(_key('posting-entry-edit'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('$w: the popup of rows back to Unposted says across the screen '
        'why each came back', (t) async {
      await _show(t, size, const ServicePostingScreen(),
          rows: [visaRow('1', 'Test Traveller One', back: true)]);
      await _tap(t, 'posting-sync-alert');
      await _tap(t, 'posting-sync-alert-view');
      final window = t.getRect(find.descendant(of: find.byType(Dialog),
          matching: find.byType(Material)).first);
      expect(window, Offset.zero & size);
      Finder at(Finder f) =>
          find.descendant(of: _key('returned-row-1'), matching: f);
      final name = t.getRect(at(find.text('Test Traveller One')));
      final pkr = t.getRect(at(find.text('PKR 45,000')));
      final why = t.getRect(at(find.textContaining('Removed from invoice')));
      expect((pkr.center.dy - name.center.dy).abs(), lessThan(4));
      expect(pkr.left, greaterThan(name.right));
      expect(why.width, greaterThan(240));
      expect(t.takeException(), isNull);
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(_key('returned-dialog'), findsNothing);
    });

    group('$w: the popup of visas without travel dates', () {
      final rows = [
        visaRow('1', 'Test Traveller One With A Longer Name', sale: 1450000,
            invoice: 'MF-INV-20261220-0001'),
        visaRow('2', 'Test Traveller Two', dates: (_d, ''),
            invoice: 'MF-INV-20261220-0001'),
      ];
      // Where it is: name, passport and type, badge and amount.
      Future<void> stacked(WidgetTester t, String id,
          {required List<String> lines, required String amount}) async {
        final card = _key('missing-dates-row-$id');
        Rect at(Finder f) =>
            t.getRect(find.descendant(of: card, matching: f));
        var under = t.getRect(card).top;
        for (final x in lines) {
          final r = at(find.text(x));
          expect(r.top, greaterThanOrEqualTo(under), reason: x);
          under = r.bottom;
        }
        final badge = at(find.byType(MissingTravelDatesBadge));
        final pkr = at(find.text(amount));
        expect(badge.top, greaterThanOrEqualTo(under));
        expect(pkr.left, greaterThan(badge.right));
        expect((pkr.center.dy - badge.center.dy).abs(), lessThan(4));
        _inside(t, card, size, upright: false);
        expect(t.takeException(), isNull);
      }

      testWidgets('has each visa line by line, on its invoice and in a search',
          (t) async {
        await _show(t, size, const ServicePostingScreen(), rows: rows);
        await _tap(t, 'posting-missing-dates-alert');
        await t.tap(find.text('See Posted'));
        await t.pumpAndSettle();
        await _tap(t, 'missing-dates-agent-AG1');
        await _tap(t, 'missing-dates-invoice-MF-INV-20261220-0001');
        await stacked(t, '1', amount: 'PKR 1,450,000', lines: [
          'Test Traveller One With A Longer Name', 'ZZ0000001 · Umrah',
        ]);
        await stacked(t, '2', amount: 'PKR 45,000',
            lines: ['Test Traveller Two', 'ZZ0000002 · Umrah']);
        expect(find.text('DATES INCOMPLETE'), findsOneWidget);
        await _tap(t, 'missing-dates-back');
        await t.enterText(_key('missing-dates-search'), 'Traveller One');
        await t.pumpAndSettle();
        await stacked(t, '1', amount: 'PKR 1,450,000', lines: [
          'Test Traveller One With A Longer Name', 'ZZ0000001 · Umrah',
          'Test Agent One · MF-INV-20261220-0001',
        ]);
      });
    });

    group('$w: the Post window', () {
      List<PostingRow> rows(int n) => [
            for (var i = 1; i <= n; i++)
              visaRow('$i', 'Test Traveller $i', back: true,
                  sale: i == 2 ? 0 : 45000),
          ];
      Future<FakePostingServer> open(WidgetTester t, {int n = 3}) async {
        final s =
            await _show(t, size, const ServicePostingScreen(), rows: rows(n));
        await _tap(t, 'posting-view-unallocated');
        await _tap(t, 'posting-tick-all');
        await _tap(t, 'posting-post');
        s.calls.clear();
        return s;
      }

      testWidgets('takes the whole screen; the Post button and the total stand '
          'in sight from the start', (t) async {
        await open(t);
        expect(t.takeException(), isNull);
        final window = t.getRect(find.descendant(of: find.byType(Dialog),
            matching: find.byType(Material)).first);
        expect(window, Offset.zero & size);
        _inside(t, _key('post-confirm'), size);
        _inside(t, _key('post-total'), size);
        _inside(t, _key('post-held'), size);
        for (final k in ['post-agent-false', 'post-rate-all', 'post-vendor-all',
            'post-cost-all', 'post-apply-all', 'post-travel-dates']) {
          _inside(t, _key(k), size, upright: false);
        }
      });

      testWidgets('shows each travelling date in one piece', (t) async {
        await _show(t, size, const ServicePostingScreen(), rows: [
          visaRow('1', 'Test Traveller One', back: true, dates: (_d, _r)),
        ]);
        await _tap(t, 'posting-view-unallocated');
        await _tap(t, 'posting-tick-all');
        await _tap(t, 'posting-post');
        for (final day in ['10 Jan 2027', '25 Jan 2027']) {
          expect(t.getSize(find.descendant(of: _key('post-travel-dates'),
              matching: find.text(day))).height, lessThan(30), reason: day);
        }
        final clear = find.descendant(of: _key('travel-return'),
            matching: find.byType(IconButton));
        _inside(t, clear, size, upright: false);
        await t.ensureVisible(clear);
        await t.pumpAndSettle();
        await t.tap(clear);
        await t.pumpAndSettle();
        expect(find.descendant(of: _key('travel-return'),
            matching: find.text('Not set')), findsOneWidget);
      });

      testWidgets('has its list: every entry can be read and filled in, and '
          'is posted', (t) async {
        final s = await open(t);
        await _tap(t, 'post-agent-false');
        await t.tap(find.text('Test Agent Two').last);
        await t.pumpAndSettle();
        for (final id in ['1', '2', '3']) {
          await t.scrollUntilVisible(_key('post-cost-$id'), 150,
              scrollable: find.descendant(of: _key('post-page'),
                  matching: find.byType(Scrollable)).first);
          await t.pumpAndSettle();
          final name = t.getRect(find.descendant(
              of: _key('post-page'), matching: find.text('Test Traveller $id')));
          for (final k in ['post-rate-$id', 'post-vendor-$id', 'post-cost-$id']) {
            _inside(t, _key(k), size, upright: false);
            expect(t.getSize(_key(k)).width, greaterThan(130), reason: k);
            expect(t.getRect(_key(k)).top, greaterThan(name.top), reason: k);
          }
        }
        await t.ensureVisible(_key('post-rate-2'));
        await t.enterText(_key('post-rate-2'), '47000');
        await t.pumpAndSettle();
        await t.ensureVisible(_key('post-description'));
        await t.pumpAndSettle();
        _inside(t, _key('post-description'), size);
        expect(t.widget<Text>(_key('post-total')).data, 'PKR 137,000');
        await t.tap(_key('post-confirm'));
        await t.pumpAndSettle();
        expect(s.calls.single, 'post 1,2,3 AG2 rates={1: 45000, 2: 47000, '
            '3: 45000}');
        expect(t.takeException(), isNull);
      });

      testWidgets('says over the Post button why dates the wrong way round are '
          'not posted, wherever the page is scrolled to', (t) async {
        final s = await _show(t, size, const ServicePostingScreen(), rows: [
          for (final i in [1, 2, 3]) visaRow('$i', 'Test Traveller $i',
              back: true, dates: (_r, _d)),
        ]);
        await _tap(t, 'posting-view-unallocated');
        await _tap(t, 'posting-tick-all');
        await _tap(t, 'posting-post');
        await _tap(t, 'post-agent-false');
        await t.tap(find.text('Test Agent Two').last);
        await t.pumpAndSettle();
        expect(_key('post-dates-wrong'), findsNothing);
        await t.drag(_key('post-page'), const Offset(0, -4000));
        await t.pumpAndSettle();
        expect(t.getRect(_key('post-description')).top, greaterThan(0));
        await t.tap(_key('post-confirm'));
        await t.pumpAndSettle();
        expect(s.calls, isEmpty);
        expect(t.widget<Text>(_key('post-dates-wrong')).data,
            'The return date cannot be before the departure date.');
        _inside(t, _key('post-dates-wrong'), size);
      });

      testWidgets('with the keyboard up, the box typed in and the Post button '
          'stand over it', (t) async {
        await open(t);
        await t.scrollUntilVisible(_key('post-rate-3'), 150,
            scrollable: find.descendant(of: _key('post-page'),
                matching: find.byType(Scrollable)).first);
        await _tap(t, 'post-rate-3');
        const keyboard = 300.0;
        t.view.viewInsets = const FakeViewPadding(bottom: keyboard);
        await t.pumpAndSettle();
        final button = t.getRect(_key('post-confirm'));
        expect(button.bottom, lessThanOrEqualTo(size.height - keyboard));
        final box = t.getRect(_key('post-rate-3'));
        expect(box.top, greaterThanOrEqualTo(0));
        expect(box.bottom, lessThanOrEqualTo(t.getRect(_key('post-total')).top));
        expect(t.takeException(), isNull);
      });

      testWidgets('draws only what is on the screen of a long list', (t) async {
        await open(t, n: 60);
        expect(_key('post-rate-60'), findsNothing);
        await t.scrollUntilVisible(_key('post-rate-60'), 900,
            scrollable: find.descendant(of: _key('post-page'),
                matching: find.byType(Scrollable)).first, maxScrolls: 80);
        _inside(t, _key('post-confirm'), size);
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('$w: a gender the sheet spelt in many words fits its box',
        (t) async {
      final odd = visaRow('1', 'Test Traveller One', back: true).saved(
          fields: {'gender': 'Male, travelling with his two brothers and son'});
      await _show(t, size, const ServicePostingScreen(), rows: [odd],
          before: (s) => s.gender = true);
      await _tap(t, 'posting-view-unallocated');
      await _tap(t, 'posting-view-1');
      await _tap(t, 'posting-entry-edit');
      await t.ensureVisible(_key('posting-entry-gender'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      _inside(t, _key('posting-entry-gender'), size);
    });
  }

  testWidgets('a laptop keeps its Post window: the boxes of an entry beside his '
      'name', (t) async {
    const size = Size(1280, 860);
    await _show(t, size, const ServicePostingScreen(),
        rows: [visaRow('1', 'Test Traveller One', back: true)]);
    await _tap(t, 'posting-view-unallocated');
    await _tap(t, 'posting-tick-all');
    await _tap(t, 'posting-post');
    expect(t.takeException(), isNull);
    final window = t.getRect(find.descendant(of: find.byType(Dialog),
        matching: find.byType(Material)).first);
    expect(window, const Rect.fromLTRB(100, 12, 1180, 848));
    final row = [for (final k in ['rate', 'vendor', 'cost'])
        t.getRect(_key('post-$k-1'))];
    expect(row[0].width, 130);
    expect((row[0].center.dy - row[2].center.dy).abs(), lessThan(2));
    expect(row[1].left, greaterThan(row[0].right));
    expect(row[2].left, greaterThan(row[1].right));
  });
}
