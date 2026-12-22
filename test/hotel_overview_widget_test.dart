// The Calendar of Hotel check-ins on the screen (D17), measured.
//
// What these pin, on a made-up Sunday 10 January 2027:
//  - one month, weeks from Monday; not before this month; Today comes
//    back to it; the month follows the Pakistan date over midnight;
//  - each day says how many arrive and leave, the same as the band when
//    the day is opened, and nothing when there is nothing; days the
//    board's bookings do not reach back to say nothing, and a line says
//    so;
//  - a press opens the day on the Board, from its top;
//  - what a screen reader hears;
//  - every W of the boards' width list, by day and at night, with a
//    hundred stays on one day: seven days across, at least 44 px for a
//    finger, no overflow, nothing cut, nothing sideways;
//  - while the bookings load, and when they do not.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/hotel_overview.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/console_hero.dart';

import 'support/ops_sample_days.dart';

const List<double> _widths = [
  1144, 1125, 1124, 1070, 1065, 1064, 1060, 1059, 985, 984, //
  976, 925, 924, 772, 608, 607, 560, 559, 358, 328,
];

double _pane(double w) => w + 48 >= 640 ? w + 48 : w + 32;

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
}

/// Hotel check-ins on its Calendar at W [w], at [now] (14:10 in Lahore on
/// 10 January 2027). [range] answers a range key.
Future<ProviderContainer> _pump(
  WidgetTester t,
  double w, {
  DateTime Function()? now,
  List<ConfirmedBooking>? bookings,
  Stream<List<ConfirmedBooking>> Function()? window,
  Stream<OpsRangeResult> Function(String key)? range,
  List<String>? opened,
  bool dark = false,
  double height = 2400,
}) async {
  final pane = _pane(w);
  t.view.physicalSize = Size(pane, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  setConsoleBrightness(dark);
  addTearDown(() => setConsoleBrightness(false));
  final all = bookings ?? sampleInvoiceDay();
  final c = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(hotelsDesk)),
      staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
      confirmedBookingsProvider.overrideWith(
          (ref) => window == null ? Stream.value(all) : window()),
      opsRangeBookingsProvider.overrideWith((ref, key) {
        opened?.add(key);
        return range == null
            ? Stream.value(OpsRangeResult(all))
            : range(key);
      }),
      opsClockProvider.overrideWithValue(now ?? () => kInvoiceNow),
    ],
  );
  addTearDown(c.dispose);
  c.read(hotelViewProvider.notifier).show(HotelView.calendar);
  await t.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: SizedBox(width: pane, child: const HotelCheckinsSection()),
      ),
    ),
  ));
  await _settle(t);
  return c;
}

Finder _day(String iso) => find.byKey(ValueKey('stays-day-$iso'));

/// What a day says, its number first.
List<String> _said(WidgetTester t, String iso) => [
      for (final e in find
          .descendant(of: _day(iso), matching: find.byType(Text))
          .evaluate())
        (e.widget as Text).data!,
    ];

/// The days on screen, first to last.
List<String> _days(WidgetTester t) => [
      for (final e in find
          .byWidgetPredicate((w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('stays-day-'))
          .evaluate())
        (e.widget.key! as ValueKey<String>).value.substring(10),
    ];

void main() {
  testWidgets('January 2027, from Monday 28 December to Sunday 31 January, '
      'and what each day holds', (t) async {
    await _pump(t, 984);
    expect(find.text('January 2027'), findsOneWidget);
    final names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final lefts = [for (final n in names) t.getRect(find.text(n)).left];
    expect(lefts, [...lefts]..sort());
    final days = _days(t);
    expect(days, hasLength(35));
    expect(days.first, '2026-12-28');
    expect(days.last, '2027-01-31');

    // By hand, from the thirteen stays.
    const holds = {
      '2027-01-04': ['4', '1 in'],
      '2027-01-05': ['5', '1 in'],
      '2027-01-06': ['6', '1 in'],
      '2027-01-07': ['7', '1 in'],
      '2027-01-09': ['9', '1 out'],
      '2027-01-10': ['10', '3 in', '1 out'],
      '2027-01-12': ['12', '1 out'],
      '2027-01-13': ['13', '1 out'],
      '2027-01-14': ['14', '1 in'],
      '2027-01-15': ['15', '1 out'],
      '2027-01-16': ['16', '1 in'],
      '2027-01-18': ['18', '2 out'],
      '2027-01-19': ['19', '1 out'],
      '2027-01-20': ['20', '1 in'],
      '2027-01-27': ['27', '1 out'],
      '2027-01-28': ['28', '1 in'],
    };
    for (final day in days) {
      expect(_said(t, day),
          holds[day] ?? ['${OpsDay.tryParse(day)!.day}'],
          reason: day);
    }
    expect(find.text('Press a day to open it on the board.'), findsOneWidget);
    expect(find.textContaining('not counted here'), findsNothing);
  });

  testWidgets('never before this month; Next month, over a year\'s end; '
      'Today comes back', (t) async {
    await _pump(t, 984);
    IconButton step(String words) => t.widget<IconButton>(find.ancestor(
        of: find.byTooltip(words), matching: find.byType(IconButton)).first);
    Future<void> press(String words) async {
      await t.tap(find.byTooltip(words));
      await t.pump();
    }

    expect(step('Previous month').onPressed, isNull);
    await press('Next month');
    expect(find.text('February 2027'), findsOneWidget);
    expect(_days(t).first, '2027-02-01');
    expect(_said(t, '2027-02-02'), ['2', '1 out']);
    expect(step('Previous month').onPressed, isNotNull);
    await press('Previous month');
    expect(find.text('January 2027'), findsOneWidget);
    expect(step('Previous month').onPressed, isNull);

    for (var i = 0; i < 12; i++) {
      await press('Next month');
    }
    expect(find.text('January 2028'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('stays-calendar-today')));
    await t.pump();
    expect(find.text('January 2027'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a day opens on the Board, from its top, with the numbers the '
      'Calendar gave it', (t) async {
    final c = await _pump(t, 358, height: 700);
    final page = t.state<ScrollableState>(find.byType(Scrollable).first);
    page.position.jumpTo(page.position.maxScrollExtent);
    await t.pump();
    await t.tap(_day('2027-01-18'));
    await _settle(t);
    expect(c.read(hotelViewProvider), HotelView.board);
    expect(c.read(hotelDayProvider).resolve(const OpsDay(2027, 1, 10)),
        const OpsDay(2027, 1, 18));
    expect(find.text('Monday, 18 January 2027'), findsOneWidget);
    expect(t.state<ScrollableState>(find.byType(Scrollable).first)
        .position.pixels, 0);
    expect(
        find.descendant(
            of: find.widgetWithText(StatCard, 'LEAVING ON 18 JAN'),
            matching: find.text('2')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.widgetWithText(StatCard, 'ARRIVING ON 18 JAN'),
            matching: find.text('0')),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('every day of the month counts what the band counts for it',
      (t) async {
    final c = await _pump(t, 984);
    final counted = {for (final d in _days(t)) d: _said(t, d).skip(1).toList()};
    for (final MapEntry(key: day, value: words) in counted.entries) {
      await t.tap(_day(day));
      await _settle(t);
      final on = OpsDay.tryParse(day)!;
      final label = dayWords(on, const OpsDay(2027, 1, 10)).toUpperCase();
      String figure(String what) => t
          .widget<HeroStat>(find.widgetWithText(HeroStat, '$what $label'))
          .value;
      final arriving = figure('ARRIVING'), leaving = figure('LEAVING');
      expect(words, [
        if (arriving != '0') '$arriving in',
        if (leaving != '0') '$leaving out',
      ], reason: day);
      c.read(hotelViewProvider.notifier).show(HotelView.calendar);
      await _settle(t);
    }
  });

  testWidgets('late in a month: the days the board does not read back to say '
      'nothing, a line says so, and one of them still opens', (t) async {
    final opened = <String>[];
    // Thursday 28 January, 14:10 in Lahore.
    final c = await _pump(t, 984,
        opened: opened, now: () => DateTime.utc(2027, 1, 28, 9, 10));
    expect(
        find.text('Days before 13 Jan are not counted here; the board '
            'counts them when you open one.'),
        findsOneWidget);
    expect(_said(t, '2027-01-10'), ['10']);
    expect(_said(t, '2027-01-12'), ['12']);
    expect(_said(t, '2027-01-13'), ['13', '1 out']);
    expect(opened, ['2027-01-12']);

    await t.tap(_day('2027-01-10'));
    await _settle(t);
    expect(c.read(hotelViewProvider), HotelView.board);
    // The board reads that day's own bookings, as it does for any day
    // picked in the past.
    expect(opened, ['2027-01-12', '2026-12-26']);
    expect(
        t
            .widget<HeroStat>(
                find.widgetWithText(HeroStat, 'ARRIVING ON 10 JAN'))
            .value,
        '3');
  });

  testWidgets('the month turns with the Pakistan date, not the device\'s',
      (t) async {
    // 23:59 in Lahore on 31 January; 19:59 in Makkah.
    var now = DateTime.utc(2027, 1, 31, 18, 59, 40);
    await _pump(t, 984, now: () => now);
    expect(find.text('January 2027'), findsOneWidget);
    now = DateTime.utc(2027, 1, 31, 19, 0, 10);
    await t.pump(const Duration(seconds: 30));
    await _settle(t);
    expect(find.text('February 2027'), findsOneWidget);
    expect(_said(t, '2027-02-02'), ['2', '1 out']);
  });

  testWidgets('a month chosen before midnight is the month on screen after '
      'it', (t) async {
    var now = DateTime.utc(2027, 1, 31, 18, 59, 40);
    await _pump(t, 984, now: () => now);
    await t.tap(find.byTooltip('Next month'));
    await t.pump();
    expect(find.text('February 2027'), findsOneWidget);
    now = DateTime.utc(2027, 1, 31, 19, 0, 10);
    await t.pump(const Duration(seconds: 30));
    await _settle(t);
    expect(find.text('February 2027'), findsOneWidget);
    // It is this month now: there is nothing before it.
    expect(
        t
            .widget<IconButton>(find
                .ancestor(
                    of: find.byTooltip('Previous month'),
                    matching: find.byType(IconButton))
                .first)
            .onPressed,
        isNull);
  });

  testWidgets('a screen reader hears the day and its numbers', (t) async {
    final semantics = t.ensureSemantics();
    await _pump(t, 984);
    for (final words in [
      'Sunday 10 January, 3 arriving, 1 leaving',
      'Thursday 14 January, 1 arriving',
      'Monday 18 January, 2 leaving',
      'Friday 8 January, nobody arriving or leaving',
    ]) {
      final found = find.bySemanticsLabel(words);
      expect(found, findsOneWidget, reason: words);
      expect(t.getSemantics(found),
          containsSemantics(isButton: true, hasTapAction: true));
    }
    semantics.dispose();
  });

  testWidgets('while the bookings load there is no month of nothing; when '
      'they fail it says so and can be asked again', (t) async {
    final window = StreamController<List<ConfirmedBooking>>.broadcast();
    addTearDown(window.close);
    await _pump(t, 984, window: () => window.stream);
    expect(find.byType(ConsoleTableSkeleton), findsOneWidget);
    expect(find.byKey(const ValueKey('stays-calendar-today')), findsNothing);
    window.addError(StateError('offline'));
    await _settle(t);
    expect(find.byType(HotelOverview), findsNothing);
    expect(find.textContaining('Try again'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  // 128 arrive and 104 leave on one day.
  final busy = [
    for (var i = 0; i < 232; i++)
      invoiceBooking(
        'MF-BKG-2701${(10 + i % 20)}-${200010 + i * 10}',
        checkIn: i < 128 ? '2027-01-20' : '2027-01-12',
        checkOut: i < 128 ? '2027-01-25' : '2027-01-20',
        names: 'Guest Sample',
      ),
  ];

  for (final dark in [false, true]) {
    group(dark ? 'at night' : 'by day', () {
      for (final w in _widths) {
        testWidgets('W $w: seven days across, whole, a finger high',
            (t) async {
          await _pump(t, w, dark: dark, bookings: busy);
          expect(t.takeException(), isNull);
          expect(_said(t, '2027-01-20'), ['20', '128 in', '104 out']);
          final week = [
            for (var d = 18; d <= 24; d++) t.getRect(_day('2027-01-$d')),
          ];
          for (final (i, r) in week.indexed) {
            expect(r.top, week.first.top);
            expect(r.height, week.first.height);
            expect(r.height, greaterThanOrEqualTo(w < 608 ? 56 : 84));
            expect(r.width, greaterThanOrEqualTo(44));
            if (i > 0) expect(r.left, greaterThan(week[i - 1].right - .1));
          }
          final page = t.getRect(find.byType(HotelOverview));
          expect(page.width, moreOrLessEquals(w));
          expect(week.first.left, greaterThanOrEqualTo(page.left));
          expect(week.last.right, lessThanOrEqualTo(page.right + .1));
          for (final f in [
            find.byKey(const ValueKey('stays-calendar-today')),
            for (final words in ['Previous month', 'Next month'])
              find
                  .ancestor(
                      of: find.byTooltip(words),
                      matching: find.byType(IconButton))
                  .first,
          ]) {
            expect(t.getSize(f).height, greaterThanOrEqualTo(44));
          }
          for (final e in find
              .descendant(
                  of: find.byType(HotelOverview),
                  matching: find.byType(RichText))
              .evaluate()) {
            final p = e.renderObject! as RenderParagraph;
            expect(p.didExceedMaxLines, isFalse,
                reason: '${p.text.toPlainText()} at W $w');
          }
          for (final e in find.byType(Scrollable).evaluate()) {
            final s = (e as StatefulElement).state as ScrollableState;
            if (axisDirectionToAxis(s.axisDirection) == Axis.horizontal) {
              expect(s.position.maxScrollExtent, 0);
            }
          }
        });
      }
    });
  }

  testWidgets('no stay at all: a month of empty days', (t) async {
    await _pump(t, 358, bookings: const []);
    for (final day in _days(t)) {
      expect(_said(t, day), hasLength(1), reason: day);
    }
    expect(t.takeException(), isNull);
  });
}
