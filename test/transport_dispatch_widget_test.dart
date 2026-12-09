// The Transport dispatch board (design 5.2, 5.3, 5.8, stream B), pumped
// whole with the sample day of 6.3 and the fake writer of 4.4.
//
// What these pin:
//  - the sample day at every W of the width list (6.1), by day and at
//    night: no overflow and no exception; the figures 12, 2, 3, 2 with
//    the captions of the picture; four columns above W 1064, two below,
//    stacked on a phone; the urgent card first and outlined; the chips
//    of the picture; nothing cut (every figure, chip, flag, booking
//    number and button word is whole);
//  - at W 1065 the longest chip moves under the time and a short one
//    stays beside it (S08);
//  - the buttons: Assign driver dark, the others white; none for a
//    view-only login, which reads the view-only line; Mark on the way
//    sends the right command and leaves updatedAt where it was; a
//    conflict and a permission denial read as plain words;
//  - the List view: the table from W 1060 with its row button on screen
//    at W 1060 and 1070 for an editor and a viewer (S03), the cards in
//    list order at W 1059;
//  - the Calendar view: No driver first, a bar opens the trip, and below
//    W 925 a lane is one tap target of at least 44 px;
//  - Pick a date rings the Saudi today and picking tomorrow lights
//    Tomorrow; the date line says Saudi date; the empty, loading, range
//    error and range full states; the after-midnight notice at 22:30
//    Saudi time (C10); the phone-only trip (C9); Manage drivers only for
//    an owner login (C7); the scoped line (C11, S15); no movement button
//    on a future day; a trip with no time;
//  - at night, the Now pill and the words on a navy and a blue bar are
//    onFill() (UX S11).
//
// The type is the real Inter (test/flutter_test_config.dart), so the
// widths measured here are the widths staff see. No overflow is ignored.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_plan.dart';
import 'package:mavensfly/features/admin/ops/ops_press.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/ops_ui.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';
import 'package:mavensfly/features/admin/ops/transport_dialogs.dart';
import 'package:mavensfly/features/admin/ops/transport_dispatch.dart';
import 'package:mavensfly/features/admin/ops/trip_logic.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/console_hero.dart';

import 'support/fake_ops_writer.dart';
import 'support/ops_sample_days.dart';

// ── Helpers ───────────────────────────────────────────────────────────

/// The boards' width list (design 6.1), in W.
const List<double> _widths = [
  1144, 1125, 1124, 1070, 1065, 1064, 1060, 1059, 985, 984, //
  976, 925, 924, 772, 608, 607, 560, 559, 358, 328,
];

/// The pane that gives W: W + 48 when that is at least 640, else W + 32
/// (design 6.3).
double _pane(double w) => w + 48 >= 640 ? w + 48 : w + 32;

void _window(WidgetTester t, double width, [double height = 3000]) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

void _night(bool dark) {
  setConsoleBrightness(dark);
  addTearDown(() => setConsoleBrightness(false));
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 50));
}

/// Pumps the board at W [w] for [me] with [bookings] (the picture's day
/// by default) at [now] (14:20 Saudi time by default), and returns the
/// fake writer behind it.
Future<FakeOpsWriter> _pump(
  WidgetTester t, {
  double w = 1144,
  StaffMember? me,
  List<ConfirmedBooking>? bookings,
  DateTime? now,
  bool extras = false,
  bool dark = false,
  Stream<List<ConfirmedBooking>>? window,
  Stream<OpsRangeResult> Function(String key, FakeOpsWriter fake)? range,
  double height = 3000,
  OpsDayPickNotifier Function()? day,
}) async {
  final clock = now ?? kTransportNow;
  final list = bookings ?? sampleTransportDay(clock, extras: extras);
  final fake = FakeOpsWriter(list, clock: () => clock);
  fake.drivers = [...sampleSavedDrivers];
  final pane = _pane(w);
  _window(t, pane, height);
  if (dark) _night(true);
  await t.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      if (day != null) transportDayProvider.overrideWith(day),
      staffSelfProvider.overrideWith((ref) => Stream.value(me ?? opsEditor)),
      staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
      confirmedBookingsProvider.overrideWith((ref) => window ?? fake.bookings),
      opsRangeBookingsProvider.overrideWith((ref, key) => range != null
          ? range(key, fake)
          : fake.bookings.map((l) => OpsRangeResult(l))),
      transportDriversProvider.overrideWith((ref) => fake.savedDrivers),
      opsClockProvider.overrideWithValue(() => clock),
      opsWriterProvider.overrideWithValue(fake),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: SizedBox(width: pane, child: const TransportDispatchSection()),
      ),
    ),
  ));
  await _settle(t);
  return fake;
}

/// The paragraph a text widget draws: the widget's own render object,
/// or, under a `semanticsLabel`, the paragraph inside its semantics.
RenderParagraph? _paragraphOf(Element e) {
  final ro = e.findRenderObject();
  if (ro is RenderParagraph) return ro;
  RenderParagraph? found;
  void visit(RenderObject r) {
    if (found != null) return;
    if (r is RenderParagraph) {
      found = r;
      return;
    }
    r.visitChildren(visit);
  }

  ro?.visitChildren(visit);
  return found;
}

/// Every paragraph showing exactly [text].
Iterable<RenderParagraph> _paragraphs(String text) =>
    find.text(text).evaluate().map(_paragraphOf).whereType<RenderParagraph>();

/// Whether a copy of [text] on screen was cut short: the console's own
/// check (test/console_dashboards_test.dart, `_cut`).
bool _cut(String text) {
  final ps = _paragraphs(text).toList();
  expect(ps, isNotEmpty, reason: '"$text" is on screen');
  return ps.any((p) => p.didExceedMaxLines);
}

/// The figures of the band, as (LABEL, value, caption), from the HeroStats
/// or, on a phone, the StatCards.
List<(String, String, String)> _figures(WidgetTester t) {
  final hero = t.widgetList<HeroStat>(find.byType(HeroStat)).toList();
  if (hero.isNotEmpty) {
    return [
      for (final h in hero) (h.label.toUpperCase(), h.value, h.caption ?? ''),
    ];
  }
  return [
    for (final s in t.widgetList<StatCard>(find.byType(StatCard)))
      (s.label.toUpperCase(), s.value, s.caption ?? ''),
  ];
}

Finder _card(String key) => find.byKey(ValueKey('card-$key'));

/// The table's sideways scroller, there only when the table is wider than
/// its box (app_table.dart).
Finder _sideways() => find.descendant(
    of: find.byWidgetPredicate((x) => x is AppTable<TripView>),
    matching: find.byWidgetPredicate((x) =>
        x is SingleChildScrollView && x.scrollDirection == Axis.horizontal));

Finder _inCard(String key, Finder f) =>
    find.descendant(of: _card(key), matching: f);

/// The edge of a trip card's ground.
BorderSide _edgeOf(WidgetTester t, String key) {
  final m = t.widget<Material>(find.byKey(ValueKey('trip-card-$key')));
  return (m.shape! as RoundedRectangleBorder).side;
}

Rect _headerRect(WidgetTester t, String title) => t.getRect(find
    .ancestor(of: find.text(title), matching: find.byType(OpsColumnHeader))
    .first);

const _urgent = kUrgentTrip; // 16:00 Requested, Jeddah Airport
const _assigned1605 = 'MF-BKG-261203-123452#c1';
const _onTheWay1450 = kNotedTrip;
const _onTheWay1515 = 'MF-BKG-261206-123455#c1';
const _pickedUp0930 = 'MF-BKG-261207-123456#c1';
const _requested2025 = 'MF-BKG-261202-123451#c1';

/// The picture's booking numbers.
const _pictureNumbers = [
  'MF-BKG-261201-123450', 'MF-BKG-261202-123451', 'MF-BKG-261203-123452',
  'MF-BKG-261204-123453', 'MF-BKG-261205-123454', 'MF-BKG-261206-123455',
  'MF-BKG-261207-123456', 'MF-BKG-261208-123457', 'MF-BKG-261209-123458',
  'MF-BKG-261210-123459', 'MF-BKG-261211-123460', 'MF-BKG-261212-123461',
];

/// The extra bookings on Today's board (`MF-BKG-261219-123468` picks up
/// after Saudi midnight, so it is on Tomorrow's).
const _extraNumbers = [
  'MF-BKG-261213-123462', 'MF-BKG-261214-123463', 'MF-BKG-261215-123464',
  'MF-BKG-261216-123465', 'MF-BKG-261217-123466', 'MF-BKG-261218-123467',
  'MF-BKG-261220-123469', 'MF-BKG-261221-123470', 'MF-BKG-261222-123471',
];

/// 03:30 Saudi time on Wednesday 9 December 2026.
final _at0330 = DateTime.utc(2026, 12, 9, 0, 30);

/// The Picked up trip whose drop-off is `9 Dec, 02:15`.
const _lateDrop = 'MF-BKG-261221-123470#c1';

/// The longest drop-off chip (6.3), on that trip once its drop-off has
/// passed: on yesterday's board when the clock reads 9 December.
const _dueChip = 'Drop-off was due 9 Dec, 02:15';

/// The board's day held on 8 December, picked, whatever the clock says.
class _Yesterday extends OpsDayPickNotifier {
  @override
  OpsDayPick build() => const OpsDayPick.picked(OpsDay(2026, 12, 8));
}

void main() {
  testWidgets('the type under test is the real Inter', (t) async {
    // The test font draws every letter one em wide: ten letters at
    // 10 px would be exactly 100 px. Inter is far narrower.
    await t.pumpWidget(MaterialApp(
      home: Center(
        child: Text('CONTACTED',
            style: AppType.eyebrow().copyWith(fontSize: 10, letterSpacing: 0)),
      ),
    ));
    final w = t.getSize(find.text('CONTACTED')).width;
    expect(w, greaterThan(50));
    expect(w, lessThan(70));
  });

  // ── The sample day at every width ─────────────────────────────────

  for (final dark in [false, true]) {
    for (final w in _widths) {
      testWidgets(
          'the sample day at W ${w.toInt()} ${dark ? 'at night' : 'by day'}: '
          'figures, columns, the urgent card first, the chips, nothing cut',
          (t) async {
        await _pump(t, w: w, dark: dark);
        expect(t.takeException(), isNull);
        final layout = OpsLayout.of(w);

        // The figures and the captions of the picture.
        expect(_figures(t), [
          ('TRIPS TODAY', '12', '1 cancelled, 1 no-show'),
          ('NOT ASSIGNED', '2', '1 within 2 hours'),
          ('ON THE ROAD', '3', '2 on the way, 1 picked up'),
          ('COMPLETED', '2', '1 dropped, still to close'),
        ]);
        expect(find.byType(HeroStat),
            layout.bandPhone ? findsNothing : findsNWidgets(4));

        // Four columns above W 1064, two below, stacked on a phone.
        final req = _headerRect(t, 'Requested');
        final da = _headerRect(t, 'Driver assigned');
        final otw = _headerRect(t, 'On the way');
        final pu = _headerRect(t, 'Picked up');
        if (layout.fourColumns) {
          expect([da.top, otw.top, pu.top], everyElement(req.top));
          expect(req.left < da.left && da.left < otw.left && otw.left < pu.left,
              isTrue);
        } else if (!layout.phone) {
          expect(da.top, req.top);
          expect(pu.top, otw.top);
          expect(otw.top, greaterThan(req.top));
          expect(otw.left, req.left);
        } else {
          expect([da.left, otw.left, pu.left], everyElement(req.left));
          expect(req.top < da.top && da.top < otw.top && otw.top < pu.top,
              isTrue);
        }

        // The urgent card is the first card in reading order, outlined.
        final cards = find.byWidgetPredicate(
            (w) => w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('card-'));
        final rects = [
          for (final e in cards.evaluate())
            ((e.widget.key! as ValueKey<String>).value,
                t.getRect(find.byWidget(e.widget))),
        ]..sort((a, b) {
            final dy = a.$2.top.compareTo(b.$2.top);
            return dy != 0 ? dy : a.$2.left.compareTo(b.$2.left);
          });
        expect(rects.first.$1, 'card-$_urgent');
        final edge = _edgeOf(t, _urgent);
        expect(edge.color, cc.warning.withValues(alpha: .6));
        expect(edge.width, 1.5);
        expect(_edgeOf(t, _assigned1605).color, cc.line);

        // The chips of the picture, in their cards.
        expect(_inCard(_urgent, find.text('Starts in 1 h 40 min')),
            findsOneWidget);
        expect(_inCard(_assigned1605, find.text('Starts in 1 h 45 min')),
            findsOneWidget);
        expect(_inCard(_requested2025, find.text('Starts in 6 h 05 min')),
            findsOneWidget);
        expect(_inCard(_onTheWay1450, find.text('Pick-up in 30 min')),
            findsOneWidget);
        expect(_inCard(_onTheWay1515, find.text('Pick-up in 55 min')),
            findsOneWidget);
        expect(_inCard(_pickedUp0930, find.text('Drop-off about 14:30')),
            findsOneWidget);

        // Nothing cut: every figure, chip, flag, number and button word.
        for (final f in _figures(t)) {
          expect(_cut(f.$1), isFalse, reason: f.$1);
          expect(_cut(f.$2), isFalse, reason: f.$2);
          expect(_cut(f.$3), isFalse, reason: f.$3);
        }
        for (final s in [
          'Starts in 1 h 40 min',
          'Starts in 1 h 45 min',
          'Starts in 6 h 05 min',
          'Starts in 4 h 10 min',
          'Pick-up in 30 min',
          'Pick-up in 55 min',
          'Drop-off about 14:30',
          'No driver assigned',
          'Hotel to hotel · no flight',
          'Flight number not entered yet',
          'COMPANY: ON REQUEST',
          'Note by Sana K. · 13:50',
          'Assign driver',
          'Mark on the way',
          'Mark picked up',
          'Mark dropped',
          'Mark completed',
          ..._pictureNumbers,
          // The step chips: in the status box, or on a phone in the
          // legend card at the foot of the page.
          '1 REQUESTED',
          '2 DRIVER ASSIGNED',
          '3 ON THE WAY',
          '4 PICKED UP',
          '5 DROPPED',
          '6 COMPLETED',
          'CANCELLED',
          'NO-SHOW',
        ]) {
          expect(_cut(s), isFalse, reason: s);
        }
        expect(find.byType(OpsLegendCard),
            layout.phone ? findsOneWidget : findsNothing);
        expect(find.text('Tuesday, 8 December 2026 · Saudi date'),
            findsOneWidget);
      });
    }
  }

  // ── The List and Calendar views at every width ────────────────────

  for (final dark in [false, true]) {
    for (final w in _widths) {
      testWidgets(
          'the extra trips on the Board, then the List and Calendar views, '
          'at W ${w.toInt()} ${dark ? 'at night' : 'by day'}: no overflow, '
          'nothing cut', (t) async {
        // An owner login sees every booking, the Transport desk's too,
        // and may press.
        await _pump(t,
            w: w, dark: dark, extras: true, height: 6000, me: opsOwner);
        final layout = OpsLayout.of(w);

        // The Board first: the longest flags, pills and labels of the
        // trips the picture leaves out.
        expect(t.takeException(), isNull);
        for (final s in [
          ..._pictureNumbers,
          ..._extraNumbers,
          'Pick-up was 1 h 05 min ago',
          'Drop-off about 9 Dec, 02:15',
          "Add the driver's name",
          'Driver name removed by a booking edit',
          'Flight number not entered yet',
          'COMPANY: ON REQUEST',
          'BOOKING ON HOLD',
          'Time not set',
          'Pick-up · Pakistan time',
        ]) {
          expect(_cut(s), isFalse, reason: s);
        }

        await t.tap(find.text('List'));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.byWidgetPredicate((x) => x is AppTable<TripView>),
            layout.listTable ? findsOneWidget : findsNothing);
        for (final n in [..._pictureNumbers, ..._extraNumbers]) {
          expect(_cut(n), isFalse, reason: n);
        }
        for (final s in [
          'Starts in 1 h 40 min',
          'Pick-up was 1 h 05 min ago',
          'Drop-off about 9 Dec, 02:15',
          'Assign driver',
          'Mark on the way',
          if (layout.listTable) ...['DRIVER ASSIGNED', 'REQUESTED'],
        ]) {
          expect(_cut(s), isFalse, reason: s);
        }

        await t.tap(find.text('Calendar'));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.byKey(const ValueKey('day-timeline')), findsOneWidget);
        expect(_cut('No time set: 1 trip'), isFalse);
        expect(_cut('No time Noor Fatima'), isFalse);
        if (layout.timelineFull) {
          // Every word inside a bar fits it whole.
          for (final e in find
              .descendant(
                  of: find.byWidgetPredicate((x) =>
                      x.key is ValueKey<String> &&
                      (x.key! as ValueKey<String>)
                          .value
                          .startsWith('timeline-bar-')),
                  matching: find.byType(Text))
              .evaluate()) {
            final p = _paragraphOf(e)!;
            expect(p.didExceedMaxLines, isFalse,
                reason: (e.widget as Text).data);
            expect(p.size.width,
                lessThanOrEqualTo(p.constraints.maxWidth + .01));
          }
        }
      });
    }
  }

  // ── The longest drop-off chip, on yesterday's board ──────────────

  for (final dark in [false, true]) {
    for (final w in _widths) {
      testWidgets(
          "yesterday's board at 03:30 Saudi time at W ${w.toInt()} "
          '${dark ? 'at night' : 'by day'}: $_dueChip is whole on the '
          'card and in the List view', (t) async {
        await _pump(t,
            w: w,
            dark: dark,
            extras: true,
            now: _at0330,
            day: _Yesterday.new);
        expect(t.takeException(), isNull);
        expect(_figures(t).first.$1, 'TRIPS YESTERDAY');
        expect(_inCard(_lateDrop, find.text(_dueChip)), findsOneWidget);
        expect(_cut(_dueChip), isFalse);

        await t.tap(find.text('List'));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(_cut(_dueChip), isFalse);
      });
    }
  }

  // ── Chips and buttons ─────────────────────────────────────────────

  testWidgets('at W 1065 the longest chip moves under the time, a short one '
      'stays beside it (S08)', (t) async {
    await _pump(t, w: 1065, extras: true);
    const late = 'MF-BKG-261222-123471#c1';
    final chip = t.getRect(_inCard(late, find.text('Pick-up was 1 h 05 min ago')));
    final time = t.getRect(_inCard(late, find.text('13:15')));
    expect(chip.top, greaterThanOrEqualTo(time.bottom));
    expect(_cut('Pick-up was 1 h 05 min ago'), isFalse);

    final short = t.getRect(_inCard(_urgent, find.text('Starts in 1 h 40 min')));
    final label = t.getRect(_inCard(_urgent, find.text('Pick-up')));
    expect(short.top, lessThan(label.bottom));
    expect(short.left, greaterThan(label.right));
  });

  testWidgets('Assign driver is the dark button, the movement steps white',
      (t) async {
    await _pump(t);
    for (final key in [_urgent, _requested2025]) {
      expect(
          _inCard(key,
              find.widgetWithText(FilledButton, 'Assign driver')),
          findsOneWidget);
    }
    for (final (key, words) in [
      (_assigned1605, 'Mark on the way'),
      (_onTheWay1450, 'Mark picked up'),
      (_pickedUp0930, 'Mark dropped'),
      ('MF-BKG-261208-123457#c1', 'Mark completed'),
    ]) {
      expect(_inCard(key, find.widgetWithText(OutlinedButton, words)),
          findsOneWidget,
          reason: words);
    }
    // Closed trips have no button.
    for (final key in [
      'MF-BKG-261209-123458#c1', // Completed
      kBoardCancelledTrip,
      'MF-BKG-261212-123461#c1', // No-show
    ]) {
      expect(_inCard(key, find.byType(ButtonStyleButton)), findsNothing);
    }
  });

  testWidgets('a card is one focus stop: its edge shows and Enter opens it; '
      'its button is a stop of its own (S12)', (t) async {
    await _pump(t);
    final ground = find.byKey(const ValueKey('trip-card-$_urgent'));
    final inside =
        find.descendant(of: ground, matching: find.byType(Padding)).first;
    // The card's own InkWell, the first focus node under its ring. The
    // focus moves in a microtask, and the ring redraws in the frame
    // after it.
    final card = Focus.of(t.element(inside));
    card.requestFocus();
    await _settle(t);
    expect(card.hasPrimaryFocus, isTrue);
    expect(_edgeOf(t, _urgent), BorderSide(color: cc.ink500, width: 2));
    // Its button is another stop: the card draws no edge for it.
    final button = Focus.of(t.element(find.descendant(
        of: _card(_urgent), matching: find.text('Assign driver'))));
    expect(button, isNot(same(card)));
    button.requestFocus();
    await _settle(t);
    expect(button.hasPrimaryFocus, isTrue);
    expect(_edgeOf(t, _urgent).color, cc.warning.withValues(alpha: .6));
    // Back on the card, Enter opens the trip.
    card.requestFocus();
    await _settle(t);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(t);
    expect(find.byType(TripDialog), findsOneWidget);
    expect(find.text('16:00 · Jeddah Airport › Makkah · Al Safa Heights'),
        findsOneWidget);
  });

  testWidgets('a view-only login sees no button and the view-only line',
      (t) async {
    await _pump(t, me: opsViewer);
    expect(find.text('View only — changes need "bookings.update".'),
        findsOneWidget);
    for (final words in [
      'Assign driver',
      'Mark on the way',
      'Mark picked up',
      'Mark dropped',
      'Mark completed',
    ]) {
      expect(find.text(words), findsNothing, reason: words);
    }
  });

  testWidgets('Mark on the way sends the command and leaves updatedAt',
      (t) async {
    final fake = await _pump(t);
    final number = _assigned1605.split('#').first;
    final before = fake.rawDoc(number)['updatedAt'];
    await t.tap(_inCard(_assigned1605, find.text('Mark on the way')));
    await _settle(t);
    expect(fake.commands, hasLength(1));
    final cmd = fake.commands.single;
    expect(cmd.number, number);
    expect(cmd.cid, 'c1');
    expect(cmd.action, OpsAction.tripAdvance);
    expect(cmd.expected, 'driverAssigned');
    final raw = fake.rawDoc(number);
    expect(raw['updatedAt'], before);
    expect((raw['ops'] as Map)['c1']['status'], 'onTheWay');
    expect(find.text('Marked on the way · 14:20'), findsOneWidget);
    // The trip moved to On the way.
    final otw = t.getRect(find
        .ancestor(
            of: find.text('On the way'),
            matching: find.byKey(const ValueKey('trip-column-onTheWay')))
        .first);
    expect(t.getRect(_card(_assigned1605)).left, closeTo(otw.left, 1));
  });

  testWidgets('a conflict and a permission denial read as plain words',
      (t) async {
    final fake = await _pump(t);
    fake.failNext = const OpsConflict('This trip changed while you were '
        'looking. It is now On the way. Nothing was saved.');
    await t.tap(_inCard(_assigned1605, find.text('Mark on the way')));
    await _settle(t);
    expect(
        find.text('This trip changed while you were looking. It is now On '
            'the way. Nothing was saved.'),
        findsOneWidget);

    ScaffoldMessenger.of(t.element(find.byType(TransportDispatchSection)))
        .clearSnackBars();
    await _settle(t);
    fake.failNext = Exception('[cloud_firestore/permission-denied] Missing '
        'or insufficient permissions.');
    await t.tap(_inCard(_assigned1605, find.text('Mark on the way')));
    await _settle(t);
    expect(find.text(kOpsDeniedText), findsOneWidget);
    expect(fake.rawDoc(_assigned1605.split('#').first)['ops'],
        isNot(containsPair('c1', containsPair('status', 'onTheWay'))));
  });

  // ── List view ─────────────────────────────────────────────────────

  for (final w in [1060.0, 1070.0]) {
    for (final me in [opsEditor, opsOwner]) {
      testWidgets(
          'the List view at W ${w.toInt()} is the table, the row buttons '
          'on screen (${me.name})', (t) async {
        await _pump(t, w: w, me: me);
        await t.tap(find.text('List'));
        await _settle(t);
        expect(find.byWidgetPredicate((x) => x is AppTable<TripView>),
            findsOneWidget);
        expect(find.text('12 rows'), findsOneWidget);
        final pane = _pane(w);
        final buttons = find.descendant(
            of: find.byWidgetPredicate((x) => x is AppTable<TripView>),
            matching: find.byWidgetPredicate((x) =>
                x is ButtonStyleButton || x is IconButton));
        expect(buttons, findsWidgets);
        expect(_sideways(), findsNothing);
        for (final e in buttons.evaluate()) {
          final r = t.getRect(find.byWidget(e.widget));
          expect(r.right, lessThanOrEqualTo(pane - 24 + .5),
              reason: '${e.widget}');
        }
        expect(find.text('Assign driver'), findsNWidgets(2));
        expect(_cut('Mark on the way'), isFalse);
        expect(_cut('DRIVER ASSIGNED'), isFalse);
        for (final n in _pictureNumbers) {
          expect(_cut(n), isFalse, reason: n);
        }
      });
    }
    testWidgets(
        'the List view at W ${w.toInt()} for a viewer: no action slot, the '
        'table on screen, a row opens the trip', (t) async {
      await _pump(t, w: w, me: opsAccounts);
      await t.tap(find.text('List'));
      await _settle(t);
      expect(find.text('12 rows'), findsOneWidget);
      expect(find.text('Assign driver'), findsNothing);
      // No action slot, so no Open icon: the row itself opens the trip.
      expect(find.byTooltip('Open'), findsNothing);
      expect(_sideways(), findsNothing);
      final number = find.text('MF-BKG-261201-123450');
      expect(t.getRect(number).right, lessThanOrEqualTo(_pane(w) - 24));
      await t.tap(number);
      await _settle(t);
      expect(find.byType(TripDialog), findsOneWidget);
    });
  }

  testWidgets('the List view at W 1059 is the cards in list order',
      (t) async {
    await _pump(t, w: 1059);
    await t.tap(find.text('List'));
    await _settle(t);
    expect(find.byWidgetPredicate((x) => x is AppTable<TripView>),
        findsNothing);
    expect(find.text('Open trips'), findsOneWidget);
    expect(find.text('Finished or closed'), findsOneWidget);
    final keys = [
      for (final e in find
          .byWidgetPredicate((w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('list-card-'))
          .evaluate())
        (
          (e.widget.key! as ValueKey<String>).value.substring('list-card-'.length),
          t.getRect(find.byWidget(e.widget)),
        ),
    ]..sort((a, b) {
        final dy = a.$2.top.compareTo(b.$2.top);
        return dy != 0 ? dy : a.$2.left.compareTo(b.$2.left);
      });
    final trips =
        tripsOn(sampleTransportDay(kTransportNow), saudiToday(kTransportNow))
          ..sort((a, b) => compareForList(a, b, kTransportNow));
    expect([for (final k in keys) k.$1], [for (final t in trips) t.key]);
  });

  // ── Calendar view ─────────────────────────────────────────────────

  testWidgets('the Calendar view: No driver first, a bar opens the trip',
      (t) async {
    await _pump(t, w: 1144);
    await t.tap(find.text('Calendar'));
    await _settle(t);
    final lanes = [
      for (final e in find
          .byWidgetPredicate((w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('timeline-lane-'))
          .evaluate())
        (
          (e.widget.key! as ValueKey<String>).value,
          t.getRect(find.byWidget(e.widget)).top,
        ),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    expect(lanes.first.$1, 'timeline-lane-No driver');
    expect(find.text('One row per driver, 00:00 to 24:00, Saudi time. Press '
            'a bar to open the trip.'),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('timeline-bar-$_urgent')));
    await _settle(t);
    expect(find.byType(TripDialog), findsOneWidget);
    expect(find.text('16:00 · Jeddah Airport › Makkah · Al Safa Heights'),
        findsOneWidget);
  });

  for (final w in [924.0, 772.0, 358.0]) {
    testWidgets('below W 925 a lane is one tap target of 44 px or more '
        '(W ${w.toInt()})', (t) async {
      await _pump(t, w: w, height: 4000);
      await t.tap(find.text('Calendar'));
      await _settle(t);
      final lane = find.byKey(const ValueKey('timeline-lane-No driver'));
      expect(lane, findsOneWidget);
      expect(t.getSize(lane).height, greaterThanOrEqualTo(44));
      await t.ensureVisible(lane);
      await t.tap(lane);
      await _settle(t);
      // Its two Requested trips and the cancelled one that never had a
      // driver (3.5: a lane counts what it draws).
      expect(find.text('No driver · 3 trips'), findsOneWidget);
    });
  }

  // ── Day buttons and the date ──────────────────────────────────────

  testWidgets('Pick a date rings the Saudi today; tomorrow lights Tomorrow',
      (t) async {
    final handle = t.ensureSemantics();
    await _pump(t);
    await t.tap(find.text('Pick a date'));
    await _settle(t);
    final picker = t.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.currentDate, DateTime(2026, 12, 8));
    await t.tap(find.text('9'));
    await t.tap(find.text('OK'));
    await _settle(t);
    expect(_figures(t).first.$1, 'TRIPS TOMORROW');
    expect(find.text('Wednesday, 9 December 2026 · Saudi date'),
        findsOneWidget);
    final node = t.getSemantics(find.widgetWithText(OutlinedButton, 'Tomorrow'));
    expect(node.hasFlag(SemanticsFlag.isSelected), isTrue);
    final today = t.getSemantics(find.widgetWithText(OutlinedButton, 'Today'));
    expect(today.hasFlag(SemanticsFlag.isSelected), isFalse);
    handle.dispose();
  });

  // ── States ────────────────────────────────────────────────────────

  testWidgets('an empty day keeps the band and shows its empty state',
      (t) async {
    await _pump(t, bookings: const []);
    expect(_figures(t).first, ('TRIPS TODAY', '0', 'none cancelled'));
    expect(find.text('No transfers on this day'), findsOneWidget);
    expect(
        find.text('No booking you can see has a transport line with a pick-up '
            'on Tuesday, 8 December.'),
        findsOneWidget);
    expect(find.byType(OpsColumnHeader), findsNothing);
  });

  testWidgets('an empty day for a login that sees every booking', (t) async {
    await _pump(t, bookings: const [], me: opsSystemAdmin);
    expect(
        find.text('No booking has a transport line with a pick-up on Tuesday, '
            '8 December.'),
        findsOneWidget);
  });

  testWidgets('loading shows — and Loading… and never 0', (t) async {
    final never = StreamController<List<ConfirmedBooking>>();
    addTearDown(never.close);
    await _pump(t, window: never.stream);
    expect(_figures(t), [
      ('TRIPS TODAY', '—', 'Loading…'),
      ('NOT ASSIGNED', '—', 'Loading…'),
      ('ON THE ROAD', '—', 'Loading…'),
      ('COMPLETED', '—', 'Loading…'),
    ]);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('console-table-skeleton')), findsOneWidget);
    expect(find.byType(OpsColumnHeader), findsNothing);
  });

  testWidgets('a window error shows the access words and Try again',
      (t) async {
    await _pump(t,
        window: Stream.error(Exception('[cloud_firestore/permission-denied] '
            'Missing or insufficient permissions.')));
    expect(_figures(t).first.$2, '—');
    expect(find.text('Could not load the trips'), findsOneWidget);
    expect(
        find.text('Your account does not have access to this data. Ask an '
            'admin to grant it under User Management.'),
        findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.byType(OpsColumnHeader), findsNothing);
  });

  testWidgets('a range error says so and Try again asks again', (t) async {
    var asked = 0;
    await _pump(t, range: (key, fake) {
      asked++;
      return Stream.error(Exception('unavailable'));
    });
    expect(
        find.text('Could not load the trips of older bookings: Exception: '
            'unavailable. The board shows only the bookings changed most '
            'recently.'),
        findsOneWidget);
    // The window still shows its trips.
    expect(_figures(t).first.$2, '12');
    final before = asked;
    await t.tap(find.text('Try again'));
    await _settle(t);
    expect(asked, greaterThan(before));
  });

  testWidgets('a full range names the date from which bookings may be missing',
      (t) async {
    await _pump(t,
        range: (key, fake) => fake.bookings.map((l) => OpsRangeResult(l,
            full: true, lastEnd: DateTime.utc(2027, 2, 14, 21))));
    expect(
        find.text('The board loaded its limit of 600 bookings. Trips of '
            'bookings that end after 15 Feb may be missing, including long '
            'packages travelling now. Search the Booking CRM if a trip is '
            'missing.'),
        findsOneWidget);
  });

  testWidgets('at 22:30 Saudi time the after-midnight notice shows and Show '
      'tomorrow selects Tomorrow (C10)', (t) async {
    final at2230 = DateTime.utc(2026, 12, 8, 19, 30);
    await _pump(t, now: at2230, extras: true);
    expect(
        find.text('1 trip after midnight starts within 2 hours and has no '
            'driver.'),
        findsOneWidget);
    // The 00:30 Lahore trip of 9 Dec is on Today's board (22:30 Saudi),
    // its card naming its own clock and date (1.9).
    expect(_card('MF-BKG-261218-123467#c1'), findsOneWidget);
    expect(
        _inCard('MF-BKG-261218-123467#c1',
            find.text('Pick-up · Pakistan time · Wed 9 Dec')),
        findsOneWidget);
    expect(_inCard('MF-BKG-261218-123467#c1', find.text('00:30')),
        findsOneWidget);
    await t.tap(find.text('Show tomorrow'));
    await _settle(t);
    expect(_figures(t).first.$1, 'TRIPS TOMORROW');
    expect(_card('MF-BKG-261219-123468#c1'), findsOneWidget);
    expect(find.text('Show tomorrow'), findsNothing);
  });

  testWidgets('a phone-only trip shows its phone and Add the driver\'s name, '
      'no amber block and no outline (C9)', (t) async {
    await _pump(t, me: transportDesk, extras: true);
    const phoneOnly = 'MF-BKG-261217-123466#c1';
    expect(_inCard(phoneOnly, find.text('+92 300 0000000')), findsOneWidget);
    expect(_inCard(phoneOnly, find.text("Add the driver's name")),
        findsOneWidget);
    expect(_inCard(phoneOnly, find.text('No driver assigned')), findsNothing);
    expect(_edgeOf(t, phoneOnly).color, cc.line);
    // The trip whose name a booking edit removed (S10).
    expect(
        _inCard('MF-BKG-261217-123466#c2',
            find.text('Driver name removed by a booking edit')),
        findsWidgets);
  });

  testWidgets('Manage drivers only for an owner login (C7)', (t) async {
    await _pump(t, me: opsOwner);
    expect(find.text('Manage drivers'), findsOneWidget);
  });

  for (final me in [superDeptNotOwner, opsSystemAdmin, opsEditor]) {
    testWidgets('no Manage drivers for ${me.name}', (t) async {
      await _pump(t, me: me);
      expect(find.text('Manage drivers'), findsNothing);
    });
  }

  testWidgets('a Sales login is scoped: the line and only its trips (S15)',
      (t) async {
    await _pump(t, me: opsViewer, extras: true);
    expect(
        find.text('You see the bookings of Sales Department and the ones '
            'assigned to you. The figures count these only.'),
        findsOneWidget);
    // The Umrah bookings assigned to the editor and the Transport
    // booking are not this login's.
    expect(_card(_requested2025), findsNothing);
    expect(_card('MF-BKG-261217-123466#c1'), findsNothing);
    expect(_card(_urgent), findsOneWidget);
  });

  testWidgets('the Transport desk sees every trip and no scoped line (C11)',
      (t) async {
    await _pump(t, me: transportDesk, extras: true);
    expect(find.textContaining('You see the bookings of'), findsNothing);
    expect(_card(_requested2025), findsOneWidget);
    expect(_card('MF-BKG-261217-123466#c1'), findsOneWidget);
    expect(find.text('View only — changes need "bookings.update".'),
        findsOneWidget);
  });

  testWidgets('no movement button on a future day', (t) async {
    await _pump(t, now: kTransportNow.subtract(const Duration(days: 1)));
    await t.tap(find.text('Tomorrow'));
    await _settle(t);
    expect(_figures(t).first.$1, 'TRIPS TOMORROW');
    expect(find.text('Mark on the way'), findsNothing);
    expect(find.text('Mark picked up'), findsNothing);
    expect(find.text('Mark dropped'), findsNothing);
    expect(find.text('Assign driver'), findsNWidgets(2));
  });

  testWidgets('a trip with no time says Time not set and sits in the strip',
      (t) async {
    await _pump(t, extras: true);
    const noTime = 'MF-BKG-261213-123462#c1';
    expect(_inCard(noTime, find.text('Time not set')), findsOneWidget);
    expect(find.text('No time Noor Fatima'), findsOneWidget);
  });

  testWidgets('at night the Now pill and the words on a navy and a blue bar '
      'are onFill() (UX S11)', (t) async {
    await _pump(t,
        dark: true,
        bookings: [...sampleTransportDay(kTransportNow), _longAssignedTrip()]);
    Color? colourOf(Finder f) =>
        t.widget<Text>(find.descendant(of: f, matching: find.byType(Text)))
            .style
            ?.color;
    expect(colourOf(find.byKey(const ValueKey('timeline-now-pill'))),
        onFill());
    expect(onFill(), cc.paper);
    // A Driver assigned bar (navy) and the Picked up 09:30 (blue), each
    // long enough to hold its words.
    expect(
        colourOf(find.byKey(const ValueKey('timeline-bar-$_longTrip#c1'))),
        onFill());
    expect(colourOf(find.byKey(const ValueKey('timeline-bar-$_pickedUp0930'))),
        onFill());
  });
}

const _longTrip = 'MF-BKG-261230-123480';

/// A Driver assigned trip from 06:00 to 11:00 Saudi time: its bar is wide
/// enough for its words at every full-layout width.
ConfirmedBooking _longAssignedTrip() => ConfirmedBooking(
      number: _longTrip,
      customerName: 'Rashid Mehmood',
      dept: 'sales',
      createdBy: 'omar.farooq@example.test',
      createdAt: DateTime.utc(2026, 12, 6, 11, 5),
      updatedAt: DateTime.utc(2026, 12, 7, 9),
      components: [
        BookingComponent(
          id: 'c1',
          kind: 'transport',
          status: ComponentStatus.confirmed,
          supplierName: 'Al Rayyan Transport',
          supplierRef: 'ART-5599',
          startAt: DateTime.utc(2026, 12, 8, 3),
          fields: const {
            'vehicle': 'Toyota HiAce',
            'pickupPoint': 'Makkah · Hilton Suites',
            'dropPoint': 'Madinah · Pullman Zamzam',
            'driverName': 'Kamran Shah',
            'driverContact': '+92 300 0000009',
            'serviceDate': '2026-12-08',
            'pickupTime': '06:00',
            'dropoffTime': '11:00',
          },
        ),
      ],
    ).rollUp(now: DateTime.utc(2026, 12, 7, 9));
