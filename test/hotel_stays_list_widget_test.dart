// The List of Hotel check-ins on the screen (D17), measured.
//
// What these pin, on a made-up Sunday 10 January 2027 with thirteen
// stays, one or more of every group, from invoices and from the desk:
//  - the nine groups: their numbers, the same as the band's for today;
//    their stays, in their order; the group of stays that do not match
//    their invoice only while there are any; on a phone one row that
//    moves sideways by itself, with the chosen group on screen;
//  - the search (a quarter of a second behind the typing, cleared by its
//    cross) and the seven filters, beside it and in the phone's sheet;
//  - how many stays are left, and that the two closed groups reach back
//    15 days unless dates are chosen;
//  - the table from W 1060 and the board's own cards below it, with
//    nothing to mark in either; a row or a card opens the stay;
//  - nothing there, one stay and 300 stays; long names; day and night;
//    every W of the boards' width list: no overflow, nothing cut but a
//    name with its tooltip, no sideways scrolling of the page, at least
//    44 px for a finger;
//  - what is read: Board, List and Calendar share one listener, dates
//    before yesterday open one more, and the 30-second timer keeps the
//    search, the filters and the place on the page.
//
// The type is the real Inter (test/flutter_test_config.dart), so a width
// measured here is the width staff see.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/hotel_dialogs.dart';
import 'package:mavensfly/features/admin/ops/hotel_stay_card.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/ops_ui.dart';
import 'package:mavensfly/features/admin/ops/stay_list_logic.dart';
import 'package:mavensfly/features/admin/ops/stay_logic.dart';
import 'package:mavensfly/features/admin/ops/stay_reads.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';
import 'package:mavensfly/features/admin/widgets/console_hero.dart';

import 'support/ops_sample_days.dart';

// ── Helpers ───────────────────────────────────────────────────────────

/// The boards' width list, in W.
const List<double> _widths = [
  1144, 1125, 1124, 1070, 1065, 1064, 1060, 1059, 985, 984, //
  976, 925, 924, 772, 608, 607, 560, 559, 358, 328,
];

double _pane(double w) => w + 48 >= 640 ? w + 48 : w + 32;

/// Sunday 10 January 2027.
const _today = OpsDay(2027, 1, 10);

/// The board's range: 15 days before yesterday.
const _boardKey = '2026-12-25';

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
}

/// Hotel check-ins on its List at W [w].
///
/// [range] is what the listener of a key answers, [bookings] whatever the
/// key; [opened] collects the keys that were listened to, [closed] the
/// ones let go.
/// The container of the tree a test pumped last, so a second [_pump] in the
/// same test takes the first tree down and lets its container go before the
/// next goes up, and [_down] can end a test with no tree standing. Left to
/// the end of the test, the providers that tree let go of while the binding
/// tore everything down left dispose timers behind, which Flutter 3.44's
/// test binding (GitHub) reported as 'A Timer is still pending even after
/// the widget tree was disposed' for every test that pumped twice; Flutter
/// 3.50 (the machine) never showed it.
ProviderContainer? _standing;

/// Takes the standing tree down, lets its timers run and its container go.
Future<void> _down(WidgetTester t) async {
  final old = _standing;
  _standing = null;
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump(const Duration(milliseconds: 1));
  old?.dispose();
}

Future<ProviderContainer> _pump(
  WidgetTester t,
  double w, {
  StaffMember me = hotelsDesk,
  List<ConfirmedBooking>? bookings,
  Stream<OpsRangeResult> Function(String key)? range,
  StayQuery query = const StayQuery(),
  HotelView view = HotelView.list,
  bool dark = false,
  double height = 5000,
  List<String>? opened,
  List<String>? closed,
}) async {
  if (_standing != null) await _down(t);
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
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(all)),
      opsRangeBookingsProvider.overrideWith((ref, key) {
        opened?.add(key);
        ref.onDispose(() => closed?.add(key));
        return range == null ? Stream.value(OpsRangeResult(all)) : range(key);
      }),
      opsClockProvider.overrideWithValue(() => kInvoiceNow),
      stayReaderProvider.overrideWithValue((
        timeline: (number, lineId) async => const [],
        invoice: (doc) async => null,
      )),
    ],
  );
  _standing = c;
  addTearDown(() {
    if (_standing == c) {
      _standing = null;
      c.dispose();
    }
  });
  c.read(hotelViewProvider.notifier).show(view);
  c.read(hotelListQueryProvider.notifier).show(query);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: SizedBox(width: pane, child: const HotelCheckinsSection()),
        ),
      ),
    ),
  );
  await _settle(t);
  return c;
}

StayQuery _query(ProviderContainer c) => c.read(hotelListQueryProvider);

Finder _chip(StayListView v) => find.byWidgetPredicate(
  (w) =>
      w is ChoiceChip &&
      w.label is Text &&
      ((w.label as Text).textSpan?.toPlainText() ?? '').startsWith(v.label),
);

/// The number on a chip, as it is written there.
String _number(WidgetTester t, StayListView v) =>
    (t.widget<ChoiceChip>(_chip(v)).label as Text).textSpan!
        .toPlainText()
        .substring(v.label.length)
        .trim();

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await _settle(t);
}

/// The stays on screen, by the last six figures of their numbers, in the
/// order they are read.
List<String> _shown(WidgetTester t) {
  final cards = find.byType(StayCard).evaluate();
  final rows = cards.isNotEmpty
      ? [
          for (final e in cards)
            (
              number: (e.widget as StayCard).stay.booking.number,
              at: t.getRect(find.byWidget(e.widget)),
            ),
        ]
      : [
          for (final e
              in find
                  .descendant(
                    of: find.byType(AppTable<StayView>),
                    matching: find.textContaining('MF-BKG-'),
                  )
                  .evaluate())
            (
              number: (e.widget as Text).data!,
              at: t.getRect(find.byWidget(e.widget)),
            ),
        ];
  rows.sort((a, b) {
    final r = a.at.top.round().compareTo(b.at.top.round());
    return r != 0 ? r : a.at.left.compareTo(b.at.left);
  });
  return [for (final r in rows) r.number.substring(r.number.length - 6)];
}

Finder _filter(String label) => find.byKey(ValueKey('stays-$label'));

/// Opens a filter of names and takes [name] from its menu.
Future<void> _choose(WidgetTester t, Finder button, String name) async {
  await _tap(t, button);
  await t.pumpAndSettle();
  await t.tap(find.text(name).last);
  await t.pumpAndSettle();
}

/// The words of a stay that may end in `…`: names, each in a tooltip.
Set<String> _names(List<ConfirmedBooking> bookings) => {
  for (final s in allStays(bookings)) ...[
    s.guest,
    s.partyLine,
    s.hotel,
    s.city,
    s.room,
    s.mealPlan,
    s.occupancy,
    s.confirmation,
    s.reasonText,
    stayHotelCity(s),
  ],
};

/// Nothing on the page is cut, except a name with its tooltip.
void _expectNothingCut(Set<String> names, String where) {
  final cut = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.findRenderObject();
    if (p is! RenderParagraph || !p.didExceedMaxLines) continue;
    final text = p.text.toPlainText();
    final tipped = find
        .ancestor(
          of: find.byElementPredicate((x) => identical(x, e)),
          matching: find.byType(Tooltip),
        )
        .evaluate()
        .isNotEmpty;
    if (!names.contains(text) || !tipped) cut.add(text);
  }
  expect(cut, isEmpty, reason: 'cut at $where');
}

/// Nothing on the page scrolls sideways, but the phone's row of groups.
void _expectNoSideways(WidgetTester t, String where) {
  for (final e in find.byType(Scrollable).evaluate()) {
    final s = (e as StatefulElement).state as ScrollableState;
    if (axisDirectionToAxis(s.axisDirection) != Axis.horizontal) continue;
    Finder within(Finder f) => find.ancestor(
      of: find.byElementPredicate((x) => identical(x, e)),
      matching: f,
    );
    if (within(
          find.byKey(const ValueKey('stays-groups')),
        ).evaluate().isNotEmpty ||
        within(find.byType(EditableText)).evaluate().isNotEmpty) {
      continue;
    }
    expect(s.position.maxScrollExtent, 0, reason: 'sideways at $where');
  }
}

/// [n] stays from tomorrow on, three a day, every third with long names.
List<ConfirmedBooking> _many(int n) => [
  for (var i = 0; i < n; i++)
    invoiceBooking(
      'MF-BKG-2701${(10 + i % 20)}-${100010 + i * 10}',
      checkIn: _today.addDays(1 + i ~/ 3).iso,
      checkOut: _today.addDays(4 + i ~/ 3).iso,
      names: i % 3 == 0
          ? 'Muhammad Abdullah Khan Sample ${'abcdefghij'[i % 10]}\n'
                'Zainab Fatima Sample'
          : 'Guest ${'abcdefghij'[i % 10]} Sample',
      hotel: i % 3 == 0
          ? 'Sample Clock Tower Residences and Conference Centre'
          : 'Sample Towers',
      ref: 'HCN-${7000 + i}',
    ),
];

/// Each group's stays, in its order, worked out by hand.
const _groups = {
  StayListView.all: [
    '100066', '100055', '100044', '100132', '100022', '100033', //
    '100011', '100110', '100077', '100121', '100143', '100088', '100099',
  ],
  StayListView.upcomingIn: ['100077', '100143', '100088', '100099'],
  StayListView.todayIn: ['100022', '100011', '100033'],
  StayListView.inHouse: ['100055', '100044', '100033'],
  StayListView.upcomingOut: [
    '100044', '100022', '100011', '100033', //
    '100143', '100077', '100088', '100099',
  ],
  StayListView.todayOut: ['100055'],
  StayListView.completed: ['100066'],
  StayListView.closed: ['100121', '100110', '100132'],
  StayListView.mismatch: ['100044', '100033', '100088'],
};

void main() {
  // ── The groups ──────────────────────────────────────────────────────

  group('the groups', () {
    testWidgets('it opens on Upcoming check-ins, and each group says how '
        'many it holds, the same as the band for today', (t) async {
      final c = await _pump(t, 984);
      expect(_query(c).view, StayListView.upcomingIn);
      for (final MapEntry(key: v, value: stays) in _groups.entries) {
        expect(_number(t, v), '${stays.length}', reason: v.label);
      }
      for (final (label, v) in [
        ('ARRIVING TODAY', StayListView.todayIn),
        ('IN HOUSE', StayListView.inHouse),
        ('LEAVING TODAY', StayListView.todayOut),
      ]) {
        expect(
          find.descendant(
            of: find.widgetWithText(HeroStat, label),
            matching: find.text(_number(t, v)),
          ),
          findsOneWidget,
          reason: label,
        );
      }
    });

    for (final w in [1144.0, 984.0, 358.0]) {
      testWidgets('W $w: pressing a group shows its stays, in its order, and '
          'how many', (t) async {
        final c = await _pump(t, w, height: w < 608 ? 9000 : 5000);
        for (final MapEntry(key: v, value: stays) in _groups.entries) {
          await _tap(t, _chip(v));
          expect(_query(c).view, v);
          expect(_shown(t), stays, reason: v.label);
          expect(
            find.text(
              stays.length == 1
                  ? '1 stay'
                  : '${stays.length} '
                        'stays',
            ),
            findsOneWidget,
            reason: v.label,
          );
          expect(t.takeException(), isNull);
        }
      });
    }

    testWidgets('a stay is in one place once, though its booking came from '
        'both listeners', (t) async {
      await _pump(t, 984, query: const StayQuery(view: StayListView.all));
      final keys = [
        for (final e in find.byType(StayCard).evaluate())
          (e.widget as StayCard).stay.key,
      ];
      expect(keys.toSet().length, keys.length);
    });

    testWidgets('Does not match its invoice is there only while there are '
        'any, or while it is the chosen one', (t) async {
      final clean = [
        for (final b in sampleInvoiceDay())
          if (!['100033', '100044', '100088'].any((n) => b.number.endsWith(n)))
            b,
      ];
      final c = await _pump(t, 984, bookings: clean);
      expect(_chip(StayListView.mismatch), findsNothing);
      expect(find.textContaining('match their invoice'), findsNothing);
      c
          .read(hotelListQueryProvider.notifier)
          .show(const StayQuery(view: StayListView.mismatch));
      await _settle(t);
      expect(_chip(StayListView.mismatch), findsOneWidget);
      expect(find.text('Every stay matches its invoice.'), findsOneWidget);
    });

    testWidgets('on a phone they are one row, and the chosen one is brought '
        'on screen without moving the page', (t) async {
      final c = await _pump(t, 358, height: 844);
      final tops = {
        for (final v in StayListView.values) t.getRect(_chip(v)).top,
      };
      expect(tops, hasLength(1));
      final page = t.state<ScrollableState>(find.byType(Scrollable).first);
      final before = page.position.pixels;
      c
          .read(hotelListQueryProvider.notifier)
          .show(const StayQuery(view: StayListView.mismatch));
      await t.pumpAndSettle();
      final chosen = t.getRect(_chip(StayListView.mismatch));
      expect(chosen.left, greaterThanOrEqualTo(0));
      expect(chosen.right, lessThanOrEqualTo(390));
      expect(page.position.pixels, before);
    });
  });

  // ── The search ──────────────────────────────────────────────────────

  group('the search', () {
    testWidgets('it follows the typing after a quarter of a second, and its '
        'cross brings everything back', (t) async {
      final c = await _pump(
        t,
        984,
        query: const StayQuery(view: StayListView.all),
      );
      final field = find.byKey(const ValueKey('stays-search'));
      expect(
        find.text('Guest, booking, invoice or confirmation no.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Clear search'), findsNothing);

      await t.enterText(field, 'hcn-77');
      await t.pump(const Duration(milliseconds: 200));
      expect(_query(c).search, '');
      await t.pump(const Duration(milliseconds: 60));
      await _settle(t);
      expect(_query(c).search, 'hcn-77');
      expect(_shown(t), ['100011', '100077']);
      expect(find.text('2 stays'), findsOneWidget);
      // The chips count what the search leaves.
      expect(_number(t, StayListView.all), '2');
      expect(_number(t, StayListView.todayIn), '1');

      await _tap(t, find.byTooltip('Clear search'));
      expect(_query(c).search, '');
      expect(find.text('13 stays'), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text, '');
    });

    for (final (words, found) in [
      ('zainab', ['100033']),
      ('SECOND SAMPLE TRAVEL', ['100033']),
      ('omar sample', ['100044', '100077']),
      ('MF-INV-270105-100088', ['100088']),
      ('270107-100143', ['100143']),
      ('garden waqas', ['100099']),
    ]) {
      testWidgets('it finds "$words"', (t) async {
        await _pump(
          t,
          984,
          query: StayQuery(view: StayListView.all, search: words),
        );
        expect(_shown(t), found);
      });
    }

    testWidgets('words nobody has: it says so, and Clear all empties the '
        'field too', (t) async {
      final c = await _pump(
        t,
        984,
        query: const StayQuery(search: 'nobody here'),
      );
      expect(find.text('No stays here'), findsOneWidget);
      expect(find.text('No stay matches these filters.'), findsOneWidget);
      expect(find.text('0 stays'), findsOneWidget);
      await _tap(t, find.byKey(const ValueKey('stays-empty-clear')));
      expect(_query(c), const StayQuery());
      expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('stays-search')))
            .controller!
            .text,
        '',
      );
      expect(find.text('4 stays'), findsOneWidget);
    });

    testWidgets('Clear all takes the words still being typed with it', (
      t,
    ) async {
      final c = await _pump(
        t,
        984,
        query: const StayQuery(hotel: 'Sample Towers'),
      );
      await t.enterText(find.byKey(const ValueKey('stays-search')), 'rida');
      await t.pump(const Duration(milliseconds: 50));
      await _tap(t, find.byKey(const ValueKey('stays-clear')));
      await t.pump(const Duration(milliseconds: 400));
      expect(_query(c), const StayQuery());
      expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('stays-search')))
            .controller!
            .text,
        '',
      );
    });
  });

  // ── The filters ─────────────────────────────────────────────────────

  group('the filters', () {
    testWidgets('hotel, vendor, agent, customer and booking status, one '
        'after another and together; Clear all', (t) async {
      final c = await _pump(
        t,
        984,
        query: const StayQuery(view: StayListView.all),
      );
      for (final label in [
        'Check-in dates', 'Check-out dates', 'Hotel', 'Vendor', //
        'Agent', 'Customer', 'Booking status',
      ]) {
        expect(find.text('$label: All'), findsWidgets, reason: label);
      }
      expect(find.byKey(const ValueKey('stays-clear')), findsNothing);

      await _choose(t, _filter('Hotel'), 'Sample Garden');
      expect(_query(c).hotel, 'Sample Garden');
      expect(find.text('Hotel: Sample Garden'), findsOneWidget);
      expect(_shown(t), ['100044', '100022', '100099']);

      await _choose(t, _filter('Agent'), 'Third Sample Agency');
      expect(_shown(t), ['100099']);
      expect(find.text('1 stay'), findsOneWidget);

      await _tap(t, find.byKey(const ValueKey('stays-clear')));
      expect(_query(c), const StayQuery(view: StayListView.all));
      expect(find.text('Hotel: All'), findsOneWidget);
      expect(find.text('13 stays'), findsOneWidget);

      await _choose(t, _filter('Vendor'), 'Sample Supplier');
      expect(_shown(t), ['100088', '100099']);
      await _choose(t, _filter('Vendor'), 'All');
      expect(_query(c).hasFilters, isFalse);

      await _choose(t, _filter('Customer'), 'Omar Sample');
      expect(_shown(t), ['100077']);
      await _tap(t, find.byKey(const ValueKey('stays-clear')));

      await _choose(
        t,
        find.byType(FilterDropdown<BookingStage?>),
        'Booking status: '
        '${BookingStage.onHold.label}',
      );
      expect(_query(c).stage, BookingStage.onHold);
      expect(find.text('No stay matches these filters.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('dates: two days from the calendar, both included; the cross '
        'takes them back', (t) async {
      final c = await _pump(t, 984, height: 1200);
      await _tap(t, _filter('Check-in dates'));
      await t.pumpAndSettle();
      final picker = find.byType(DateRangePickerDialog);
      expect(picker, findsOneWidget);
      // The Pakistan date is today's in the calendar.
      expect(
        t.widget<DateRangePickerDialog>(picker).currentDate,
        DateTime(2027, 1, 10),
      );
      Finder day(String d) =>
          find.descendant(of: picker, matching: find.text(d)).first;
      await t.tap(day('16'));
      await t.pumpAndSettle();
      await t.tap(day('20'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(_query(c).checkIn, (
        from: const OpsDay(2027, 1, 16),
        to: const OpsDay(2027, 1, 20),
      ));
      expect(
        find.text('Check-in dates: 16 Jan to 20 Jan 2027'),
        findsOneWidget,
      );
      expect(_shown(t), ['100143', '100088']);

      await _tap(t, find.byTooltip('All dates'));
      expect(_query(c).checkIn, isNull);
      expect(find.text('Check-in dates: All'), findsOneWidget);
    });

    testWidgets('how the chosen dates read', (t) async {
      const day = OpsDay(2027, 1, 10);
      final c = await _pump(t, 984);
      for (final (dates, words) in [
        ((from: day, to: day), '10 Jan 2027'),
        ((from: day, to: day.addDays(25)), '10 Jan to 4 Feb 2027'),
        (
          (from: const OpsDay(2026, 12, 28), to: day),
          '28 Dec 2026 to 10 Jan 2027',
        ),
      ]) {
        c
            .read(hotelListQueryProvider.notifier)
            .show(StayQuery(checkOut: dates));
        await _settle(t);
        expect(find.text('Check-out dates: $words'), findsOneWidget);
      }
    });

    testWidgets('a long name is cut at 32 letters in the button and whole in '
        'the tooltips of the button and of the menu', (t) async {
      const long =
          'Second Sample Travel and Tours International (Private) '
          'Limited';
      final c = await _pump(
        t,
        984,
        query: const StayQuery(view: StayListView.all),
      );
      await _tap(t, _filter('Agent'));
      await t.pumpAndSettle();
      expect(find.byTooltip(long), findsWidgets);
      await t.tap(find.text('Second Sample Travel and Tours I…').last);
      await t.pumpAndSettle();
      expect(_query(c).agent, long);
      expect(
        find.text('Agent: Second Sample Travel and Tours I…'),
        findsOneWidget,
      );
      expect(find.byTooltip(long), findsWidgets);
      expect(_shown(t), ['100033']);
    });

    testWidgets('a name chosen earlier that no stay has now can still be '
        'taken back', (t) async {
      final c = await _pump(
        t,
        984,
        query: const StayQuery(hotel: 'Sample Palace'),
      );
      expect(find.text('Hotel: Sample Palace'), findsOneWidget);
      expect(find.text('No stay matches these filters.'), findsOneWidget);
      await _choose(t, _filter('Hotel'), 'All');
      expect(_query(c).hotel, '');
      expect(t.takeException(), isNull);
    });

    for (final dark in [false, true]) {
      testWidgets(
        'on a phone they open in a sheet, ${dark ? 'at night' : 'by '
                  'day'}, and the page counts behind it',
        (t) async {
          final c = await _pump(t, 358, height: 844, dark: dark);
          expect(find.text('Filters'), findsOneWidget);
          expect(_filter('Hotel'), findsNothing);
          await _tap(t, find.byKey(const ValueKey('stays-filter-more')));
          await t.pumpAndSettle();
          // All seven, across the sheet, a finger high.
          for (final label in ['Hotel', 'Vendor', 'Agent', 'Customer']) {
            final box = t.getRect(_filter(label));
            expect(box.width, moreOrLessEquals(358), reason: label);
            expect(
              t
                  .getSize(
                    find.descendant(
                      of: _filter(label),
                      matching: find.byType(DropdownButton<String>),
                    ),
                  )
                  .height,
              greaterThanOrEqualTo(44),
              reason: label,
            );
          }
          for (final f in [
            _filter('Check-in dates'),
            _filter('Check-out dates'),
            find.byKey(const ValueKey('stays-filter-done')),
          ]) {
            expect(t.getSize(f).height, greaterThanOrEqualTo(44));
          }
          expect(
            t.getSize(find.byType(DropdownButton<BookingStage?>)).height,
            greaterThanOrEqualTo(44),
          );
          expect(find.byKey(const ValueKey('stays-clear')), findsNothing);

          await _choose(t, _filter('Hotel'), 'Sample Garden');
          expect(_query(c).hotel, 'Sample Garden');
          expect(find.byKey(const ValueKey('stays-clear')), findsOneWidget);
          await t.tap(find.text('Show stays'));
          await t.pumpAndSettle();
          expect(_filter('Hotel'), findsNothing);
          expect(find.text('Filters on'), findsOneWidget);
          expect(find.text('1 stay'), findsOneWidget);

          // Clear all in the sheet leaves the sheet open.
          await _tap(t, find.byKey(const ValueKey('stays-filter-more')));
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('stays-clear')));
          await t.pumpAndSettle();
          expect(_query(c), const StayQuery());
          expect(find.text('Hotel: All'), findsOneWidget);
          await t.tap(find.text('Show stays'));
          await t.pumpAndSettle();
          expect(find.text('Filters'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
      );
    }
  });

  // ── How many, and how far back ──────────────────────────────────────

  group('how far back', () {
    const words = 'The last 15 days. Choose dates to see older stays.';
    testWidgets('only the two closed groups say it, and only without dates', (
      t,
    ) async {
      final c = await _pump(t, 984);
      for (final v in StayListView.values) {
        c.read(hotelListQueryProvider.notifier).show(StayQuery(view: v));
        await _settle(t);
        expect(
          find.text(words),
          v == StayListView.completed || v == StayListView.closed
              ? findsOneWidget
              : findsNothing,
          reason: v.label,
        );
      }
      c
          .read(hotelListQueryProvider.notifier)
          .show(
            StayQuery(
              view: StayListView.completed,
              checkOut: (from: _today.addDays(-1), to: _today),
            ),
          );
      await _settle(t);
      expect(find.text(words), findsNothing);
      expect(_shown(t), ['100066']);
    });
  });

  // ── The table and the cards ─────────────────────────────────────────

  group('the table, from W 1060', () {
    testWidgets('its eight columns, what each says, and six more to choose', (
      t,
    ) async {
      await _pump(t, 1144, query: const StayQuery(view: StayListView.all));
      final table = t.widget<AppTable<StayView>>(
        find.byType(AppTable<StayView>),
      );
      expect(
        [
          for (final c in table.columns)
            if (!c.hiddenByDefault) c.label,
        ],
        [
          'Guest', 'Hotel', 'Check-in', 'Check-out', 'Room', //
          'Booking and invoice', 'Confirmation no.', 'Status',
        ],
      );
      expect(
        [
          for (final c in table.columns)
            if (c.hiddenByDefault) c.label,
        ],
        [
          'Vendor', 'Meal plan', 'Booking status', 'All guests', 'Phone', //
          'Country',
        ],
      );
      expect(table.showSearch, isFalse);
      expect(table.exportName, 'hotel-stays');

      // One row, whole: an agent's stay the desk checked in, that its
      // invoice says something else about.
      final row = table.rows.firstWhere(
        (s) => s.booking.number.endsWith('100033'),
      );
      expect(
        [for (final c in table.columns) c.text(row)],
        [
          'Muhammad Abdullah Khan Sample · +4 more · Agent: Second Sample '
              'Travel and Tours International (Private) Limited',
          'Sample Clock Tower Residences and Conference Centre · Makkah',
          '10 Jan 2027',
          '18 Jan 2027 · 8 nights',
          'Quadruple × 2 · 3 adults, 2 children',
          'MF-BKG-270104-100033 · MF-INV-270104-100033 · Invoice '
              'MF-INV-270104-100033 now says: check-out 20 Jan 2027 · rooms 3',
          'HCN-90210',
          'Checked in',
          '',
          'Breakfast',
          'Confirmed',
          'Muhammad Abdullah Khan Sample, Zainab Fatima Sample, Hamza Sample, '
              'Ayesha Sample, Ibrahim Sample',
          '+92 300 0000000',
          '',
        ],
      );
      expect(find.text('Agent: Sample Agency'), findsWidgets);
      expect(find.text('Customer: Omar Sample'), findsOneWidget);
      expect(find.text('None yet'), findsOneWidget);
      expect(find.text('Guest did not arrive.'), findsOneWidget);
      // Nothing to mark here.
      expect(find.text('Mark checked in'), findsNothing);
      expect(find.text('Mark checked out'), findsNothing);
    });

    testWidgets('a row opens the stay, where the marks are', (t) async {
      await _pump(t, 1144, height: 1400);
      await _tap(t, find.text('Rida Sample'));
      await t.pumpAndSettle();
      expect(find.byType(StayDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(StayDialog),
          matching: find.text('Rida Sample, Saad Sample, Tahir Sample'),
        ),
        findsOneWidget,
      );
      expect(find.text('Open booking'), findsOneWidget);
    });

    testWidgets('300 stays: fifty to a page', (t) async {
      await _pump(t, 1144, bookings: _many(300), height: 1200);
      expect(find.text('300 stays'), findsOneWidget);
      expect(find.text('Showing 1–50 of 300'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('the cards, below W 1060', () {
    testWidgets('two across; the agent or customer, the invoice, why a stay '
        'is closed; nothing to mark; a press opens the stay', (t) async {
      await _pump(t, 984, query: const StayQuery(view: StayListView.all));
      final cards = t.widgetList<StayCard>(find.byType(StayCard)).toList();
      expect(cards, hasLength(13));
      expect(cards.every((c) => !c.canEdit), isTrue);
      final first = t.getRect(find.byWidget(cards[0]));
      final second = t.getRect(find.byWidget(cards[1]));
      expect(second.top, first.top);
      expect(second.left, greaterThan(first.right));
      expect(find.text('Mark checked in'), findsNothing);
      expect(find.text('Mark checked out'), findsNothing);
      expect(find.text('Customer: Omar Sample'), findsOneWidget);
      expect(find.text('MF-INV-270105-100077'), findsOneWidget);
      expect(find.text('Guest did not arrive.'), findsOneWidget);
      expect(
        find.text('Taken off invoice MF-INV-270106-100110'),
        findsOneWidget,
      );
      expect(find.text('This sale is on another booking'), findsOneWidget);

      await _tap(t, find.text('Zubair Sample'));
      await t.pumpAndSettle();
      expect(find.byType(StayDialog), findsOneWidget);
      expect(
        find.text(
          'Cancelled by itself, because the invoice no longer has '
          'this stay. If the invoice gets it back, the stay comes back '
          'too.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('300 stays on a phone: only what is on screen is built, and '
        'the last one can be reached', (t) async {
      await _pump(t, 358, bookings: _many(300), height: 844);
      expect(find.text('300 stays'), findsOneWidget);
      final page = t.state<ScrollableState>(find.byType(Scrollable).first);
      page.position.jumpTo(1200);
      await t.pump();
      expect(find.byType(StayCard).evaluate().length, lessThan(8));
      // The end is a guess until the last card was built.
      for (var i = 0; i < 60 && page.position.extentAfter > 0; i++) {
        page.position.jumpTo(page.position.maxScrollExtent);
        await t.pumpAndSettle();
      }
      expect(_shown(t).last, '103000');
      expect(t.takeException(), isNull);
    });
  });

  // ── Every size ──────────────────────────────────────────────────────

  for (final dark in [false, true]) {
    group(dark ? 'at night' : 'by day', () {
      for (final w in _widths) {
        testWidgets('W $w: every group, nothing cut, nothing sideways', (
          t,
        ) async {
          final sample = sampleInvoiceDay();
          final names = _names(sample);
          final c = await _pump(t, w, bookings: sample, dark: dark);
          expect(
            find.byType(AppTable<StayView>),
            w >= 1060 ? findsOneWidget : findsNothing,
          );
          expect(
            find.byType(StayCard),
            w >= 1060 ? findsNothing : findsWidgets,
          );
          for (final v in StayListView.values) {
            c.read(hotelListQueryProvider.notifier).show(StayQuery(view: v));
            await _settle(t);
            expect(t.takeException(), isNull, reason: '${v.label}, W $w');
            _expectNothingCut(names, '${v.label}, W $w');
            _expectNoSideways(t, '${v.label}, W $w');
          }
          // A finger on every chip, field and filter.
          for (final f in [
            for (final v in StayListView.values) _chip(v),
            find.byKey(const ValueKey('stays-search')),
            if (w >= 608) ...[
              _filter('Check-in dates'),
              _filter('Check-out dates'),
              for (final label in ['Hotel', 'Vendor', 'Agent', 'Customer'])
                find.descendant(
                  of: _filter(label),
                  matching: find.byType(DropdownButton<String>),
                ),
              find.byType(DropdownButton<BookingStage?>),
            ] else
              find.byKey(const ValueKey('stays-filter-more')),
            find.byWidgetPredicate(
              (x) => x is SegmentedFilter && x.options.length == 3,
            ),
          ]) {
            expect(
              t.getSize(f).height,
              greaterThanOrEqualTo(44),
              reason: '${f.describeMatch(Plurality.one)}, W $w',
            );
          }
        });
      }
    });
  }

  testWidgets('W 1144: "+N more" stands under the guest\'s name, not beside '
      'it, so a common name has the column and is whole', (t) async {
    await _pump(t, 1144, query: const StayQuery(view: StayListView.all));
    final table = find.byType(AppTable<StayView>);
    Finder inTable(String text) =>
        find.descendant(of: table, matching: find.text(text));
    // Beside "+1 more" these read "Kamran Sam…" on the 1366 laptop.
    for (final name in ['Kamran Sample', 'Waqas Sample', 'Hina Sample']) {
      expect(inTable(name), findsOneWidget);
      expect(
        t.renderObject<RenderParagraph>(inTable(name)).didExceedMaxLines,
        isFalse,
        reason: '$name is whole',
      );
    }
    expect(inTable('+1 more'), findsWidgets);
    // The count stands under the name, from the same left edge.
    final name = inTable('Muhammad Abdullah Khan Sample');
    final more = inTable('+4 more');
    expect(name, findsOneWidget);
    expect(more, findsOneWidget);
    expect(
      t.getRect(more).top,
      greaterThanOrEqualTo(t.getRect(name).bottom - 1),
    );
    expect(t.getRect(more).left, t.getRect(name).left);
    // A name longer than the column is still cut, whole in its tooltip.
    expect(
      find.ancestor(of: name, matching: find.byType(Tooltip)),
      findsOneWidget,
    );
  });

  for (final w in [1060.0, 984.0, 358.0, 328.0]) {
    testWidgets('W $w: one stay, and none', (t) async {
      await _pump(t, w, bookings: _many(1));
      expect(find.text('1 stay'), findsOneWidget);
      expect(_shown(t), hasLength(1));
      expect(t.takeException(), isNull);

      await _pump(t, w, bookings: const []);
      expect(find.text('0 stays'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _down(t);
    });
  }

  // ── Nothing there, not all there, not there yet ─────────────────────

  testWidgets('an empty group says what it would hold', (t) async {
    final c = await _pump(t, 984, bookings: const []);
    for (final (v, words) in [
      (StayListView.all, 'No hotel stay was found.'),
      (StayListView.upcomingIn, 'No stay is waiting to check in after today.'),
      (StayListView.todayIn, 'Nobody checks in today.'),
      (StayListView.inHouse, 'No guest is marked as checked in.'),
      (
        StayListView.upcomingOut,
        'No stay is waiting to check out after today.',
      ),
      (StayListView.todayOut, 'Nobody checks out today.'),
      (StayListView.completed, 'No stay was checked out in the last 15 days.'),
      (StayListView.closed, 'No stay was cancelled in the last 15 days.'),
    ]) {
      c.read(hotelListQueryProvider.notifier).show(StayQuery(view: v));
      await _settle(t);
      expect(find.text('No stays here'), findsOneWidget, reason: v.label);
      expect(find.text(words), findsOneWidget, reason: v.label);
      expect(find.byKey(const ValueKey('stays-empty-clear')), findsNothing);
    }
  });

  testWidgets('the limit: the List says so in its own words', (t) async {
    await _pump(
      t,
      984,
      range: (key) => Stream.value(
        OpsRangeResult(
          sampleInvoiceDay(),
          full: true,
          lastEnd: DateTime.utc(2027, 3, 1),
        ),
      ),
    );
    expect(
      find.text(
        'The list loaded its limit of 600 bookings. Choose shorter '
        'dates to see every stay.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('The board loaded its limit'), findsNothing);
  });

  testWidgets('older bookings did not load: it says so, shows what it has, '
      'and Try again asks once more', (t) async {
    var asked = 0;
    await _pump(
      t,
      984,
      range: (key) {
        asked++;
        return asked == 1
            ? Stream.error(StateError('offline'))
            : Stream.value(const OpsRangeResult([]));
      },
    );
    expect(
      find.textContaining('Could not load the stays of older bookings'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'The list shows only the bookings changed most '
        'recently.',
      ),
      findsOneWidget,
    );
    expect(find.text('4 stays'), findsOneWidget);
    await _tap(t, find.text('Try again'));
    expect(asked, 2);
    expect(find.textContaining('Could not load'), findsNothing);
  });

  // ── What is read ────────────────────────────────────────────────────

  group('what is read', () {
    testWidgets('Board, List and Calendar share one listener, whatever is '
        'searched or filtered from yesterday on', (t) async {
      final opened = <String>[];
      final c = await _pump(t, 984, opened: opened, view: HotelView.board);
      for (final v in [...HotelView.values, HotelView.board]) {
        c.read(hotelViewProvider.notifier).show(v);
        await _settle(t);
      }
      c.read(hotelViewProvider.notifier).show(HotelView.list);
      for (final q in [
        const StayQuery(view: StayListView.all, search: 'sample'),
        const StayQuery(view: StayListView.completed),
        StayQuery(checkIn: (from: _today.addDays(-1), to: _today)),
        StayQuery(checkIn: (from: _today, to: _today.addDays(60))),
      ]) {
        c.read(hotelListQueryProvider.notifier).show(q);
        await _settle(t);
      }
      expect(opened, [_boardKey]);
    });

    testWidgets('older dates open one listener of their own; until it '
        'answers no other dates stand in for them; its stays open whole', (
      t,
    ) async {
      final opened = <String>[], closed = <String>[];
      final older = StreamController<OpsRangeResult>();
      addTearDown(older.close);
      final november = invoiceBooking(
        'MF-BKG-261101-200010',
        names: 'Old Sample',
        checkIn: '2026-11-10',
        checkOut: '2026-11-14',
        ops: stayOps('checkedOut', '2026-11-10', DateTime.utc(2026, 11, 14, 7)),
      );
      final c = await _pump(
        t,
        984,
        opened: opened,
        closed: closed,
        range: (key) => key.contains('|')
            ? older.stream
            : Stream.value(OpsRangeResult(sampleInvoiceDay())),
      );
      c
          .read(hotelListQueryProvider.notifier)
          .show(
            const StayQuery(
              view: StayListView.completed,
              checkIn: (from: OpsDay(2026, 11, 1), to: OpsDay(2026, 11, 30)),
            ),
          );
      await _settle(t);
      expect(opened, [_boardKey, '2026-10-17|2027-01-29']);
      expect(find.byType(ConsoleTableSkeleton), findsOneWidget);
      expect(find.byType(StayCard), findsNothing);
      expect(find.textContaining(RegExp(r'^\d+ stays?$')), findsNothing);

      older.add(OpsRangeResult([november]));
      await _settle(t);
      expect(_shown(t), ['200010']);
      expect(find.text('1 stay'), findsOneWidget);

      // The board does not have this stay; the List's own range has.
      await _tap(t, find.text('Old Sample').first);
      await t.pumpAndSettle();
      expect(find.byType(StayDialog), findsOneWidget);
      expect(find.text('This stay is no longer on the board.'), findsNothing);
      expect(find.text('MF-INV-261101-200010'), findsWidgets);
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();

      await _tap(t, find.byKey(const ValueKey('stays-clear')));
      expect(closed, ['2026-10-17|2027-01-29']);
      expect(find.text('1 stay'), findsOneWidget);
      expect(_shown(t), ['100066']);
      expect(opened, hasLength(2));
    });

    testWidgets('while the older dates load, the board\'s own bookings are '
        'not shown as if they were all of them', (t) async {
      final older = StreamController<OpsRangeResult>();
      addTearDown(older.close);
      final c = await _pump(
        t,
        984,
        range: (key) => key.contains('|')
            ? older.stream
            : Stream.value(OpsRangeResult(sampleInvoiceDay())),
      );
      // What the board read last, as the real listener records it.
      c
          .read(lastOpsRangeProvider.notifier)
          .record(OpsRangeResult(sampleInvoiceDay()));
      c
          .read(hotelListQueryProvider.notifier)
          .show(
            const StayQuery(
              view: StayListView.completed,
              checkIn: (from: OpsDay(2026, 11, 1), to: OpsDay(2027, 1, 10)),
            ),
          );
      await _settle(t);
      // One of the board's stays is in these dates; there may be more.
      expect(find.byType(ConsoleTableSkeleton), findsOneWidget);
      expect(find.byType(StayCard), findsNothing);
      older.add(
        OpsRangeResult([
          invoiceBooking(
            'MF-BKG-261101-200010',
            names: 'Old Sample',
            checkIn: '2026-11-10',
            checkOut: '2026-11-14',
            ops: stayOps(
              'checkedOut',
              '2026-11-10',
              DateTime.utc(2026, 11, 14, 7),
            ),
          ),
        ]),
      );
      await _settle(t);
      expect(_shown(t), ['100066', '200010']);
    });
  });

  testWidgets('the 30-second timer keeps the words, the filters, the group '
      'and the place on the page', (t) async {
    final c = await _pump(t, 358, bookings: _many(300), height: 844);
    await t.enterText(find.byKey(const ValueKey('stays-search')), 'guest');
    await t.pump(const Duration(milliseconds: 300));
    await _settle(t);
    final q = _query(c);
    expect(q.search, 'guest');
    final page = t.state<ScrollableState>(find.byType(Scrollable).first);
    page.position.jumpTo(2400);
    await t.pump();
    final seen = _shown(t);
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(seconds: 30));
      await _settle(t);
    }
    expect(_query(c), q);
    expect(page.position.pixels, 2400);
    expect(_shown(t), seen);
    page.position.jumpTo(400);
    await t.pump();
    expect(find.text('guest'), findsOneWidget);
  });

  testWidgets('words half typed survive a tick, and a notice that comes', (
    t,
  ) async {
    final range = StreamController<OpsRangeResult>();
    addTearDown(range.close);
    final c = await _pump(t, 984, range: (_) => range.stream);
    range.add(OpsRangeResult(sampleInvoiceDay()));
    await _settle(t);
    final field = find.byKey(const ValueKey('stays-search'));
    await t.tap(field);
    await t.enterText(field, 'ri');
    // The 600 limit is reached meanwhile: one more line under the field.
    range.add(
      OpsRangeResult(
        sampleInvoiceDay(),
        full: true,
        lastEnd: DateTime.utc(2027, 3, 1),
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('loaded its limit'), findsOneWidget);
    expect(t.widget<TextField>(field).controller!.text, 'ri');
    expect(FocusScope.of(t.element(field)).focusedChild, isNotNull);
    await t.enterText(field, 'rida');
    await t.pump(const Duration(milliseconds: 300));
    await _settle(t);
    expect(_query(c).search, 'rida');
    expect(_shown(t), ['100077']);
  });

  // ── The switch, and the page under it ───────────────────────────────

  testWidgets('on a phone a change of view keeps the switch under the thumb', (
    t,
  ) async {
    await _pump(t, 358, view: HotelView.board, height: 700);
    final page = find.byType(Scrollable).first;
    t.state<ScrollableState>(page).position.jumpTo(480);
    await t.pump();
    Finder tab(String label) => find.descendant(
      of: find.byWidgetPredicate(
        (w) => w is SegmentedFilter && w.options.length == 3,
      ),
      matching: find.text(label),
    );
    double top() => t.getRect(tab('Board')).top;
    final at = top();
    expect(at, inInclusiveRange(40, 660));
    for (final label in ['List', 'Board', 'List']) {
      await t.tap(tab(label));
      await _settle(t);
      expect(top(), moreOrLessEquals(at), reason: label);
    }
    // The Calendar is shorter: the page can only move down to its end.
    await t.tap(tab('Calendar'));
    await t.pumpAndSettle();
    expect(top(), inInclusiveRange(at, 660));
    expect(t.takeException(), isNull);
  });

  testWidgets('the notice above the stays, and Show them', (t) async {
    final c = await _pump(
      t,
      358,
      query: const StayQuery(hotel: 'Sample Garden', search: 'waqas'),
    );
    // It counts every stay, not only what the filters leave.
    expect(find.text('3 stays do not match their invoice.'), findsOneWidget);
    final press = find.text('Show them');
    expect(
      t
          .getSize(find.ancestor(of: press, matching: find.byType(TextButton)))
          .height,
      greaterThanOrEqualTo(44),
    );
    await _tap(t, press);
    expect(_query(c), const StayQuery(view: StayListView.mismatch));
    expect(_shown(t), ['100044', '100033', '100088']);
    // They are on screen: nothing left to show.
    expect(find.text('Show them'), findsNothing);
    expect(find.byType(OpsNoticeRow), findsNothing);
  });

  // ── Other logins ────────────────────────────────────────────────────

  group('other logins', () {
    testWidgets('a login that may only look sees the same List, and no line '
        'about changes it cannot make here', (t) async {
      await _pump(
        t,
        984,
        me: opsAccounts,
        query: const StayQuery(view: StayListView.all),
      );
      expect(find.text('13 stays'), findsOneWidget);
      expect(find.textContaining('View only'), findsNothing);
    });

    testWidgets('a login of another department sees what the Booking CRM '
        'shows it, and the line that says so', (t) async {
      final other = StaffMember(
        email: 'umrah.desk@example.test',
        name: 'Other Sample',
        department: Department.umrah,
        perms: const {'bookings.view': true},
        permsConfigured: true,
      );
      await _pump(
        t,
        984,
        me: other,
        query: const StayQuery(view: StayListView.all),
      );
      expect(find.text('0 stays'), findsOneWidget);
      expect(
        find.text(
          'You see the bookings of ${Department.umrah.label} and '
          'the ones assigned to you. The figures count these only.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('no amount of money anywhere, for any login', (t) async {
      for (final me in [hotelsDesk, opsOwner, opsAccounts]) {
        await _pump(
          t,
          1144,
          me: me,
          query: const StayQuery(view: StayListView.all),
        );
        expect(
          find.textContaining(RegExp(r'PKR|Rs\.?\s?\d|SAR|300,?000')),
          findsNothing,
          reason: me.name,
        );
      }
      await _down(t);
    });
  });

  // ── What a screen reader hears ──────────────────────────────────────

  testWidgets('a card reads its stay, and a chip its group, its number and '
      'whether it is chosen', (t) async {
    final semantics = t.ensureSemantics();
    await _pump(t, 984, query: const StayQuery(view: StayListView.closed));
    expect(
      find.bySemanticsLabel(
        RegExp(
          r'^Danish Sample, agent Sample Agency, 5 guests, Sample Towers, '
          r'Makkah, check-in Thursday 7 January, No-show, Guest did not '
          r'arrive\.\. Press to open\.$',
        ),
      ),
      findsOneWidget,
    );
    expect(
      t.getSemantics(_chip(StayListView.closed)),
      containsSemantics(
        label: 'Cancelled or no-show  3',
        isButton: true,
        isSelected: true,
      ),
    );
    semantics.dispose();
  });
}
