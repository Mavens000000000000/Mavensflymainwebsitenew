// The operations boards' shared pieces (design 4.3.8, stream S),
// measured.
//
// What these pin:
//  - OpsLayout: every threshold of the design, and one pixel either
//    side of it, in W (the width inside the page padding);
//  - the band at every W of the boards' width list, by day and at
//    night: no overflow; four HeroStats, 2 x 2, in the band from W 560;
//    under it none, and four white StatCards after the band, two to a
//    row, each half the band's own box; every day button an
//    OutlinedButton; the chosen one says so and keeps the keyboard
//    focus when it is pressed; nothing cut, and no day button's word
//    wraps at W 358 and 328; the amber dot only on a figure that asks
//    for it, has loaded and is above 0, on HeroStat and on StatCard;
//    the arrangement follows the layout it is given, whatever the box
//    or the window;
//  - a StatCard's dot hung in its left padding, so the label keeps its
//    full width (lead decision L1), and the two-line boxes whose text
//    stops growing where the box does, at 1.5 x;
//  - the small pieces: the focus edge (the card's own, not its
//    button's), a styled detail row, a flag in sentence case, the
//    status box with and without its steps on its ink50 ground, the
//    clock's words and what a screen reader hears,
//    the reason and note dialogs (empty refused, trimmed returned),
//    and the rest of the file's widgets in brief;
//  - the three shared widgets the boards extend: at the defaults of
//    their new parameters HeroStat, StatCard, SegmentedFilter and
//    SegmentedOption build exactly the tree they built at the branch
//    point (verbatim copies at the end of this file), so the
//    dashboards and the console's 135 filters, the quotation flow's
//    B2C / B2B choice among them, are unchanged; and a compact filter
//    shows four two-digit tabs whole on a 358 px phone.
//
// The type is the real Inter (test/flutter_test_config.dart loads the
// bundled faces before any test runs), so a width measured here is the
// width staff see. The first test proves that. No overflow is ignored
// anywhere in this file.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/features/admin/ops/ops_ui.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';
import 'package:mavensfly/features/admin/widgets/console_hero.dart';

// ── Helpers ───────────────────────────────────────────────────────────

typedef _Figure = ({String label, String value, String caption, bool warn});

/// The transport band's figures, with the longest caption the design
/// measured (3.4) on its amber figure.
const List<_Figure> _tripFigures = [
  (label: 'Trips today', value: '12', caption: '1 cancelled, 1 no-show', warn: false),
  (
    label: 'Not assigned',
    value: '2',
    caption: '12 past pick-up time, 14 within 2 hours',
    warn: true
  ),
  (label: 'On the road', value: '3', caption: '2 on the way, 1 picked up', warn: false),
  (label: 'Completed', value: '2', caption: '1 dropped, still to close', warn: false),
];

/// The hotel band's, with its longest caption and its longest label
/// (3.7).
const List<_Figure> _stayFigures = [
  (
    label: 'Arriving today',
    value: '16',
    caption: '16 still to arrive, 12 checked in, 3 no-show',
    warn: false
  ),
  (label: 'In house', value: '14', caption: '3 of them leave today', warn: false),
  (label: 'Leaving today', value: '5', caption: '4 still to leave, 1 checked out', warn: false),
  (label: 'No confirmation number', value: '1', caption: '1 arriving', warn: true),
];

/// The boards' width list (design 6.1), in W.
const List<double> _widths = [
  1144, 1125, 1124, 1070, 1065, 1064, 1060, 1059, 985, 984, //
  976, 925, 924, 772, 608, 607, 560, 559, 358, 328,
];

const _title = 'Transport dispatch';
const _subtitle =
    'Every transfer of the day in one place, so that no trip is missed.';
const _date = 'Wednesday, 30 December 2026 · Saudi date';

/// The pane that gives W: W + 48 when that is at least 640, else W + 32
/// (design 6.3).
double _pane(double w) => w + 48 >= 640 ? w + 48 : w + 32;

void _window(WidgetTester t, double width, [double height = 2400]) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

void _night(bool dark) {
  setConsoleBrightness(dark);
  addTearDown(() => setConsoleBrightness(false));
}

Widget _app(Widget body) => MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(body: body),
    );

/// The band as a board lays it out: inside the page padding, W wide.
Widget _bandPage(
  double w, {
  List<_Figure> figures = _tripFigures,
  OpsDayButton selected = OpsDayButton.today,
  VoidCallback? onToday,
  VoidCallback? onTomorrow,
  VoidCallback? onPickDate,
}) =>
    _app(SingleChildScrollView(
      padding: EdgeInsets.all(_pane(w) >= 640 ? AppSpace.lg : AppSpace.md),
      child: OpsBand(
        layout: OpsLayout.of(w),
        title: _title,
        subtitle: _subtitle,
        dateLabel: _date,
        figures: figures,
        selected: selected,
        onToday: onToday ?? () {},
        onTomorrow: onTomorrow ?? () {},
        onPickDate: onPickDate ?? () {},
      ),
    ));

/// Every paragraph showing exactly [text] (or, for a rich text, that
/// plain text).
Iterable<RenderParagraph> _paragraphs(WidgetTester t, String text) => find
    .text(text)
    .evaluate()
    .map((e) => e.findRenderObject())
    .whereType<RenderParagraph>();

/// Whether any copy of [text] on screen was cut short: the console's
/// own check (test/console_dashboards_test.dart, `_cut`).
bool _cut(WidgetTester t, String text) {
  final ps = _paragraphs(t, text).toList();
  expect(ps, isNotEmpty, reason: '"$text" is on screen');
  return ps.any((p) => p.didExceedMaxLines);
}

const _warnDot = ValueKey('warn-dot');

/// The height the text of [p] takes, laid out at its own width with its
/// own scaler and line limit, whatever height of box it was given: a
/// text taller than its box paints outside it.
double _textHeight(RenderParagraph p) {
  final painter = TextPainter(
    text: p.text,
    textDirection: p.textDirection,
    textScaler: p.textScaler,
    maxLines: p.maxLines,
    locale: p.locale,
    strutStyle: p.strutStyle,
    textWidthBasis: p.textWidthBasis,
    textHeightBehavior: p.textHeightBehavior,
  )..layout(maxWidth: p.size.width);
  final height = painter.height;
  painter.dispose();
  return height;
}

/// The button a label sits in.
Finder _buttonOf(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

/// The colour a button's own Material paints.
Color? _fillOf(WidgetTester t, String label) => t
    .widget<Material>(find
        .descendant(of: _buttonOf(label), matching: find.byType(Material))
        .first)
    .color;

/// The widget tree under [widget] (not counting [widget] itself), one
/// line per element with its configuration, the size and place of
/// every box and the text of every paragraph, hash codes left out.
Future<List<String>> _treeOf(WidgetTester t, Widget widget,
    {double? width}) async {
  await t.pumpWidget(_app(Align(
    alignment: Alignment.topLeft,
    child: width == null ? widget : SizedBox(width: width, child: widget),
  )));
  await t.pump();
  // Hash codes differ from run to run, and the copies below differ
  // from today's widgets only in their names.
  String plain(String s) => s
      .replaceAll(RegExp(r'#[0-9a-f]{5}'), '#')
      .replaceAll(RegExp(r'\bBaseline(?=[A-Z])'), '');
  final lines = <String>[];
  void visit(Element e, int depth) {
    final pad = '  ' * depth;
    lines.add('$pad${plain(e.widget.toString())}');
    if (e is RenderObjectElement) {
      final ro = e.renderObject;
      if (ro is RenderBox && ro.hasSize) {
        lines.add('$pad= ${ro.size} at ${ro.localToGlobal(Offset.zero)}');
      }
      if (ro is RenderParagraph) {
        lines.add('$pad= ${plain(ro.text.toStringDeep())}');
      }
    }
    e.visitChildren((c) => visit(c, depth + 1));
  }

  t.element(find.byWidget(widget)).visitChildren((c) => visit(c, 0));
  return lines;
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

  // ── OpsLayout ─────────────────────────────────────────────────────

  group('OpsLayout.of', () {
    test('every threshold of the design, and one pixel either side', () {
      // (W, flag, expected) for W one below, at and one above each
      // threshold of section 5.1.
      final cases = <(double, bool Function(OpsLayout), bool)>[
        (607, (l) => l.phone, true),
        (608, (l) => l.phone, false),
        (609, (l) => l.phone, false),
        (559, (l) => l.bandPhone, true),
        (560, (l) => l.bandPhone, false),
        (561, (l) => l.bandPhone, false),
        (983, (l) => l.bandWide, false),
        (984, (l) => l.bandWide, false),
        (985, (l) => l.bandWide, true),
        (923, (l) => l.timelineFull, false),
        (924, (l) => l.timelineFull, false),
        (925, (l) => l.timelineFull, true),
        (1063, (l) => l.fourColumns, false),
        (1064, (l) => l.fourColumns, false),
        (1065, (l) => l.fourColumns, true),
        (1123, (l) => l.fullDetail, false),
        (1124, (l) => l.fullDetail, false),
        (1125, (l) => l.fullDetail, true),
        (1059, (l) => l.staysTable, false),
        (1060, (l) => l.staysTable, true),
        (1061, (l) => l.staysTable, true),
        (1059, (l) => l.listTable, false),
        (1060, (l) => l.listTable, true),
        (1061, (l) => l.listTable, true),
      ];
      for (final (w, flag, expected) in cases) {
        expect(flag(OpsLayout.of(w)), expected, reason: 'W $w');
      }
    });

    test('the windows of the design read as it says', () {
      // 1440: everything wide.
      final laptop = OpsLayout.of(1144);
      expect(
          [
            laptop.phone,
            laptop.bandPhone,
            laptop.bandWide,
            laptop.timelineFull,
            laptop.fourColumns,
            laptop.fullDetail,
            laptop.staysTable,
            laptop.listTable,
          ],
          [false, false, true, true, true, true, true, true]);
      // 1366: as 1440 but without full detail.
      final common = OpsLayout.of(1070);
      expect([common.fourColumns, common.fullDetail, common.listTable],
          [true, false, true]);
      // 1024 (drawer): two columns, band stacked, cards, full timeline.
      final drawer = OpsLayout.of(976);
      expect(
          [
            drawer.fourColumns,
            drawer.bandWide,
            drawer.staysTable,
            drawer.timelineFull,
            drawer.phone,
          ],
          [false, false, false, true, false]);
      // 820: the timeline stacks too.
      expect(OpsLayout.of(772).timelineFull, isFalse);
      expect(OpsLayout.of(772).phone, isFalse);
      // 390 and 360: the phone in every respect.
      for (final w in [358.0, 328.0]) {
        final phone = OpsLayout.of(w);
        expect([phone.phone, phone.bandPhone], [true, true]);
      }
      expect(OpsLayout.of(1144).w, 1144);
      expect(OpsLayout.of(772), OpsLayout.of(772));
      expect(OpsLayout.of(772).hashCode, OpsLayout.of(772).hashCode);
      expect(OpsLayout.of(772) == OpsLayout.of(773), isFalse);
    });
  });

  // ── The band ──────────────────────────────────────────────────────

  for (final dark in [false, true]) {
    group(dark ? 'the band at night' : 'the band by day', () {
      for (final w in _widths) {
        testWidgets('W $w', (t) async {
          _window(t, _pane(w));
          _night(dark);
          for (final figures in [_tripFigures, _stayFigures]) {
            await t.pumpWidget(_bandPage(w, figures: figures));
            await t.pump();
            expect(t.takeException(), isNull);

            final band = t.getRect(find.byType(ConsoleHero));
            expect(band.width, moreOrLessEquals(w), reason: 'the band is W');

            final Type holder = w >= 560 ? HeroStat : StatCard;
            final tiles = find.byType(holder);
            expect(tiles, findsNWidgets(4));
            final r = [for (var i = 0; i < 4; i++) t.getRect(tiles.at(i))];
            // Always 2 x 2: two rows of two, left to right, and the
            // tiles in a row level.
            expect(r[0].top, moreOrLessEquals(r[1].top));
            expect(r[2].top, moreOrLessEquals(r[3].top));
            expect(r[2].top, greaterThan(r[0].bottom));
            expect(r[1].left, greaterThan(r[0].right));
            expect(r[0].left, moreOrLessEquals(r[2].left));
            expect(r[1].left, moreOrLessEquals(r[3].left));
            expect(r[0].height, moreOrLessEquals(r[1].height));
            expect(r[2].height, moreOrLessEquals(r[3].height));
            if (w >= 560) {
              expect(find.byType(StatCard), findsNothing);
              for (final x in r) {
                expect(x.left, greaterThanOrEqualTo(band.left));
                expect(x.right, lessThanOrEqualTo(band.right));
                expect(x.top, greaterThanOrEqualTo(band.top));
                expect(x.bottom, lessThanOrEqualTo(band.bottom));
              }
            } else {
              // Under the band, each half the band's own box.
              expect(find.byType(HeroStat), findsNothing);
              for (final x in r) {
                expect(x.top, greaterThan(band.bottom));
                expect(x.width, moreOrLessEquals((band.width - 12) / 2));
              }
            }

            // Every day button is an OutlinedButton; nothing is filled.
            for (final label in ['Today', 'Tomorrow', 'Pick a date']) {
              expect(t.widget(_buttonOf(label)), isA<OutlinedButton>(),
                  reason: label);
            }
            expect(find.byWidgetPredicate((x) => x is FilledButton),
                findsNothing);

            // Nothing cut: the figures, the heading, the buttons.
            for (final f in figures) {
              for (final s in [f.label.toUpperCase(), f.value, f.caption]) {
                expect(_cut(t, s), isFalse, reason: '"$s" at W $w');
              }
            }
            for (final s in [
              _title,
              _subtitle,
              _date,
              'OPERATIONS',
              'Today',
              'Tomorrow',
              'Pick a date',
            ]) {
              expect(_cut(t, s), isFalse, reason: '"$s" at W $w');
            }

            // One amber dot, on the one figure that asks for it.
            final warned = figures.firstWhere((f) => f.warn);
            expect(find.byKey(_warnDot), findsOneWidget);
            expect(
                find.descendant(
                    of: find.widgetWithText(
                        holder, warned.label.toUpperCase()),
                    matching: find.byKey(_warnDot)),
                findsOneWidget);
          }
        });
      }
    });
  }

  testWidgets('the band is laid out from W, never measured inside it (S05)',
      (t) async {
    // Each band sits in a box, or a window, of ANOTHER arrangement's
    // width and must still follow the layout it is given. A band that
    // measured its own box, or read the window, would follow those.
    Future<void> pump(double w,
        {required double box, required double window}) async {
      _window(t, window);
      await t.pumpWidget(_app(SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: SizedBox(
            width: box,
            child: OpsBand(
              layout: OpsLayout.of(w),
              title: _title,
              subtitle: _subtitle,
              dateLabel: _date,
              figures: _tripFigures,
              selected: OpsDayButton.today,
              onToday: () {},
              onTomorrow: () {},
              onPickDate: () {},
            ),
          ),
        ),
      )));
      await t.pump();
      expect(t.takeException(), isNull, reason: 'W $w in a $box box');
    }

    Rect heading() => t.getRect(find.text(_title));
    Rect figure() => t.getRect(find.byType(HeroStat).first);
    Rect today() => t.getRect(_buttonOf('Today'));

    // W 772 in a 1144 box: stacked, as W 772 is (heading, figures,
    // then the buttons), not side by side as a 1144 box would be.
    await pump(772, box: 1144, window: 1440);
    expect(find.byType(HeroStat), findsNWidgets(4));
    expect(find.byType(StatCard), findsNothing);
    expect(figure().top, greaterThan(heading().bottom));
    expect(figure().left, moreOrLessEquals(heading().left));
    expect(today().top, greaterThan(figure().bottom));

    // W 1144 in a 772 box: side by side, as W 1144 is.
    await pump(1144, box: 772, window: 1440);
    expect(find.byType(HeroStat), findsNWidgets(4));
    expect(find.byType(StatCard), findsNothing);
    expect(figure().left, greaterThan(heading().right));
    expect(figure().left, greaterThan(today().right));
    expect(figure().top, lessThan(today().top));

    // W 358 in a 1144 box of a wide window: the phone band, and its
    // four figures after it as StatCards, each half the band's own box.
    await pump(358, box: 1144, window: 1440);
    expect(find.byType(HeroStat), findsNothing);
    final band = t.getRect(find.byType(ConsoleHero));
    final cards = find.byType(StatCard);
    expect(cards, findsNWidgets(4));
    for (var i = 0; i < 4; i++) {
      final r = t.getRect(cards.at(i));
      expect(r.top, greaterThan(band.bottom));
      expect(r.width, moreOrLessEquals((1144 - 12) / 2));
    }

    // W 772 in a phone's window: still the stacked band, the figures
    // in it.
    await pump(772, box: 772, window: 390);
    expect(find.byType(HeroStat), findsNWidgets(4));
    expect(find.byType(StatCard), findsNothing);
    expect(figure().top, greaterThan(heading().bottom));
    expect(today().top, greaterThan(figure().bottom));
  });

  testWidgets('side by side from W 985: heading and buttons left, figures right',
      (t) async {
    _window(t, _pane(1144));
    await t.pumpWidget(_bandPage(1144));
    final heading = t.getRect(find.text(_title));
    final today = t.getRect(_buttonOf('Today'));
    final figures = t.getRect(find.byType(HeroStat).first);
    expect(today.top, greaterThan(heading.bottom));
    expect(figures.left, greaterThan(heading.right));
    expect(figures.left, greaterThan(today.right));
  });

  testWidgets(
      'the chosen day says so, and keeps the keyboard focus when pressed (S21)',
      (t) async {
    final semantics = t.ensureSemantics();
    for (final w in [1144.0, 772.0, 358.0]) {
      _window(t, _pane(w));
      var chosen = OpsDayButton.today;
      await t.pumpWidget(StatefulBuilder(
        builder: (context, setState) => _bandPage(
          w,
          selected: chosen,
          onToday: () => setState(() => chosen = OpsDayButton.today),
          onTomorrow: () => setState(() => chosen = OpsDayButton.tomorrow),
          onPickDate: () => setState(() => chosen = OpsDayButton.pick),
        ),
      ));
      await t.pump();
      expect(t.getSemantics(find.text('Today')),
          containsSemantics(isButton: true, isSelected: true),
          reason: 'W $w');
      for (final other in ['Tomorrow', 'Pick a date']) {
        expect(t.getSemantics(find.text(other)),
            containsSemantics(
                isButton: true, hasSelectedState: true, isSelected: false),
            reason: '$other at W $w');
      }
      expect(_fillOf(t, 'Today'), Colors.white, reason: 'the lit one is white');
      expect(_fillOf(t, 'Tomorrow'), isNot(Colors.white));

      // Tomorrow, from the keyboard: focus it, press Enter.
      final node = Focus.of(t.element(find.text('Tomorrow')));
      node.requestFocus();
      await t.pump();
      expect(node.hasPrimaryFocus, isTrue);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(chosen, OpsDayButton.tomorrow, reason: 'W $w');
      // The same button, still holding the focus, now lit.
      final after = Focus.of(t.element(find.text('Tomorrow')));
      expect(after, same(node), reason: 'W $w');
      expect(after.hasPrimaryFocus, isTrue, reason: 'W $w');
      expect(t.widget(_buttonOf('Tomorrow')), isA<OutlinedButton>());
      expect(_fillOf(t, 'Tomorrow'), Colors.white);
      expect(_fillOf(t, 'Today'), isNot(Colors.white));
      expect(
          t.getSemantics(find.text('Tomorrow')),
          containsSemantics(
              isButton: true, isSelected: true, isFocused: true),
          reason: 'W $w');
      expect(t.getSemantics(find.text('Today')),
          containsSemantics(isButton: true, isSelected: false));

      // Pick a date, with Space.
      final pick = Focus.of(t.element(find.text('Pick a date')));
      pick.requestFocus();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(chosen, OpsDayButton.pick);
      expect(Focus.of(t.element(find.text('Pick a date'))), same(pick));
      expect(pick.hasPrimaryFocus, isTrue);
      expect(t.getSemantics(find.text('Pick a date')),
          containsSemantics(isButton: true, isSelected: true));
      expect(t.takeException(), isNull);
    }
    semantics.dispose();
  });

  testWidgets('no day button word wraps on a phone (S09)', (t) async {
    for (final w in [358.0, 328.0]) {
      _window(t, _pane(w));
      await t.pumpWidget(_bandPage(w));
      await t.pump();
      expect(t.takeException(), isNull);
      // A Row of three stretched buttons, no calendar icon.
      expect(
          find.descendant(
              of: find.byType(ConsoleHero),
              matching: find.byIcon(Icons.calendar_today_outlined)),
          findsOneWidget,
          reason: 'only the date line keeps its icon');
      final today = t.getRect(_buttonOf('Today'));
      final tomorrow = t.getRect(_buttonOf('Tomorrow'));
      final pick = t.getRect(_buttonOf('Pick a date'));
      expect(tomorrow.top, moreOrLessEquals(today.top));
      expect(pick.top, moreOrLessEquals(today.top));
      expect(tomorrow.width, greaterThan(today.width));
      expect(pick.width, greaterThan(tomorrow.width));
      for (final label in ['Today', 'Tomorrow', 'Pick a date']) {
        final p = _paragraphs(t, label).single;
        expect(p.didExceedMaxLines, isFalse, reason: '$label at W $w');
        // One line: the label's own box is one 14 px line high.
        expect(p.size.height, lessThan(24), reason: '$label at W $w');
        final shown = t.getRect(find.text(label)).width / p.size.width;
        if (w == 358) {
          expect(shown, moreOrLessEquals(1.0), reason: '$label whole at 358');
        } else {
          expect(shown, greaterThan(0.95), reason: '$label at 328');
        }
      }
    }
  });

  testWidgets(
      'the amber dot shows only on a figure that asks for it, has loaded '
      'and is above 0 (S07, S21)', (t) async {
    const figures = <_Figure>[
      (label: 'Asks above zero', value: '2', caption: 'two', warn: true),
      (label: 'Asks at zero', value: '0', caption: 'none', warn: true),
      (label: 'Asks loading', value: '—', caption: 'Loading…', warn: true),
      (label: 'Does not ask', value: '3', caption: 'three', warn: false),
    ];
    for (final w in [1144.0, 772.0, 358.0]) {
      _window(t, _pane(w));
      await t.pumpWidget(_bandPage(w, figures: figures));
      await t.pump();
      final Type holder = w >= 560 ? HeroStat : StatCard;
      Finder dotIn(String label) => find.descendant(
          of: find.widgetWithText(holder, label.toUpperCase()),
          matching: find.byKey(_warnDot));
      expect(dotIn('Asks above zero'), findsOneWidget, reason: 'W $w');
      expect(dotIn('Asks at zero'), findsNothing, reason: 'W $w');
      expect(dotIn('Asks loading'), findsNothing, reason: 'W $w');
      expect(dotIn('Does not ask'), findsNothing, reason: 'W $w');
      expect(find.byKey(_warnDot), findsOneWidget);
    }
  });

  // ── HeroStat and StatCard: the two new parameters ─────────────────

  testWidgets('the dot is 8 px, amber for its ground, and never read out',
      (t) async {
    final semantics = t.ensureSemantics();
    // On the band: the night amber, which reads on navy by day too.
    await t.pumpWidget(_app(const Center(
      child: SizedBox(
        width: 240,
        child: HeroStat(
            label: 'Not assigned', value: '2', caption: 'x', warn: true),
      ),
    )));
    expect(t.getSize(find.byKey(_warnDot)), const Size(8, 8));
    expect(t.widget(find.byKey(_warnDot)), isA<ExcludeSemantics>());
    Color dotColour() => (t
            .widget<DecoratedBox>(find.descendant(
                of: find.byKey(_warnDot),
                matching: find.byType(DecoratedBox)))
            .decoration as BoxDecoration)
        .color!;
    expect(dotColour(), ConsoleDark.warning);
    // On a white tile, by day and at night: cc.warning.
    for (final dark in [false, true]) {
      _night(dark);
      await t.pumpWidget(_app(Center(
        child: StatCard(
            width: 173,
            label: 'Not assigned',
            value: '2',
            caption: 'x',
            warn: true),
      )));
      expect(t.getSize(find.byKey(_warnDot)), const Size(8, 8));
      expect(t.widget(find.byKey(_warnDot)), isA<ExcludeSemantics>());
      expect(dotColour(), cc.warning);
      // Left of the label, centred on its line.
      final dot = t.getRect(find.byKey(_warnDot));
      final label = t.getRect(find.text('NOT ASSIGNED'));
      expect(dot.right, lessThanOrEqualTo(label.left));
      expect(dot.center.dy, moreOrLessEquals(label.center.dy, epsilon: 1));
    }
    semantics.dispose();
  });

  testWidgets(
      "a warn StatCard hangs its dot in the left padding, on the label's "
      'first line, and the label keeps its full width (lead decision L1)',
      (t) async {
    for (final lines in [1, 2]) {
      for (final icon in [null, Icons.flag_outlined]) {
        Future<(Rect, Rect)> pump({required bool warn}) async {
          await t.pumpWidget(_app(Center(
            child: StatCard(
                width: 158,
                icon: icon,
                label: 'No confirmation number',
                value: '1',
                caption: '1 arriving',
                warn: warn,
                textLines: lines),
          )));
          expect(t.takeException(), isNull);
          return (
            t.getRect(find.byType(StatCard)),
            t.getRect(find.text('NO CONFIRMATION NUMBER')),
          );
        }

        final why = '$lines line(s), ${icon == null ? 'no icon' : 'an icon'}';
        final (plainCard, plainLabel) = await pump(warn: false);
        expect(find.byKey(_warnDot), findsNothing);
        final (card, label) = await pump(warn: true);
        // The tile and its label are where they are without the dot,
        // and as wide: the dot takes none of the label's room.
        expect(card, plainCard, reason: why);
        expect(label, plainLabel, reason: why);
        // The dot: in the 16 px padding inside the 1 px edge, centred
        // in it, 4 px clear of the edge and of what follows it.
        final dot = t.getRect(find.byKey(_warnDot));
        expect(dot.size, const Size(8, 8));
        expect(dot.left, moreOrLessEquals(card.left + 1 + 4), reason: why);
        expect(dot.right, moreOrLessEquals(card.left + 1 + 16 - 4),
            reason: why);
        // On the middle of the label's first line: one line is the
        // label's own box; two start at its top, 10.5 x 1.3 px each.
        final firstLine = lines == 1 ? label.height : 10.5 * 1.3;
        expect(dot.center.dy,
            moreOrLessEquals(label.top + firstLine / 2, epsilon: 0.01),
            reason: why);
      }
    }
  });

  testWidgets(
      'two-line captions and labels wrap once, in boxes of fixed height, so '
      'tiles stay level (S06)', (t) async {
    // HeroStat: the narrowest band tile (W just above 984) and the
    // longest caption beside a short one.
    await t.pumpWidget(_app(Center(
      child: SizedBox(
        width: 2 * 240.8 + 12,
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: HeroStat(
                  label: 'Arriving today',
                  value: '16',
                  caption: '16 still to arrive, 12 checked in, 3 no-show',
                  captionLines: 2),
            ),
            SizedBox(width: 12),
            Expanded(
              child: HeroStat(
                  label: 'In house',
                  value: '14',
                  caption: 'none leave today',
                  captionLines: 2),
            ),
          ],
        ),
      ),
    )));
    final long =
        _paragraphs(t, '16 still to arrive, 12 checked in, 3 no-show').single;
    expect(long.didExceedMaxLines, isFalse);
    final tiles = find.byType(HeroStat);
    expect(t.getSize(tiles.at(0)).height,
        moreOrLessEquals(t.getSize(tiles.at(1)).height));
    expect(t.takeException(), isNull);

    // StatCard: the phone tiles at W 358 and 328, the longest label
    // beside a short one.
    for (final w in [358.0, 328.0]) {
      final tile = (w - 12) / 2;
      await t.pumpWidget(_app(Center(
        child: Wrap(
          spacing: 12,
          children: [
            StatCard(
                width: tile,
                label: 'No confirmation number',
                value: '1',
                caption: '1 arriving',
                warn: true,
                textLines: 2),
            StatCard(
                width: tile,
                label: 'Arriving today',
                value: '16',
                caption: '16 still to arrive, 12 checked in, 3 no-show',
                textLines: 2),
          ],
        ),
      )));
      for (final s in [
        'NO CONFIRMATION NUMBER',
        'ARRIVING TODAY',
        '16 still to arrive, 12 checked in, 3 no-show',
        '1 arriving',
      ]) {
        expect(_cut(t, s), isFalse, reason: '"$s" at W $w');
      }
      final cards = find.byType(StatCard);
      expect(t.getSize(cards.at(0)).height,
          moreOrLessEquals(t.getSize(cards.at(1)).height));
      expect(t.takeException(), isNull);

      // On one line, as every other tile keeps it, the label would
      // have ended in "…": that is what the second line is for.
      await t.pumpWidget(_app(Center(
        child: StatCard(
            width: tile, label: 'No confirmation number', value: '1'),
      )));
      expect(_cut(t, 'NO CONFIRMATION NUMBER'), isTrue, reason: 'W $w');
    }
  });

  testWidgets(
      'a figure with no caption shows none, and its tile stays as tall as '
      'the one beside it, in the band and under it (L3)', (t) async {
    // The hotel band on a day nobody leaves: its Leaving figure has no
    // caption at all.
    const quiet = <_Figure>[
      (label: 'Arriving today', value: '1', caption: '1 still to arrive', warn: false),
      (label: 'In house', value: '0', caption: 'none leave today', warn: false),
      (label: 'Leaving today', value: '0', caption: '', warn: false),
      (label: 'No confirmation number', value: '0', caption: 'all stays have one', warn: true),
    ];
    for (final w in [1144.0, 984.0, 772.0, 560.0, 559.0, 358.0, 328.0]) {
      _window(t, _pane(w));
      await t.pumpWidget(_bandPage(w, figures: quiet));
      await t.pump();
      expect(t.takeException(), isNull, reason: 'W $w');
      final Type holder = w >= 560 ? HeroStat : StatCard;
      final tiles = find.byType(holder);
      expect(tiles, findsNWidgets(4), reason: 'W $w');
      expect(t.getSize(tiles.at(2)).height,
          moreOrLessEquals(t.getSize(tiles.at(3)).height),
          reason: 'W $w: the Leaving tile and the one beside it');
      // The tile says its label and its figure, and nothing under them.
      final words = [
        for (final e in find
            .descendant(of: tiles.at(2), matching: find.byType(Text))
            .evaluate())
          (e.widget as Text).data ?? '',
      ].where((s) => s.isNotEmpty).toList();
      expect(words, ['LEAVING TODAY', '0'], reason: 'W $w');
    }
  });

  testWidgets(
      'at W 328, NO CONFIRMATION NUMBER with its amber dot takes two lines '
      '(design 5.1.1)', (t) async {
    const w = 328.0;
    _window(t, _pane(w));
    await t.pumpWidget(_bandPage(w, figures: _stayFigures));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(_cut(t, 'NO CONFIRMATION NUMBER'), isFalse);
    // The dot is on that tile, and the label has the tile's whole
    // width inside its 1 px edge and 16 px padding.
    final tile = find.widgetWithText(StatCard, 'NO CONFIRMATION NUMBER');
    expect(find.descendant(of: tile, matching: find.byKey(_warnDot)),
        findsOneWidget);
    final p = _paragraphs(t, 'NO CONFIRMATION NUMBER').single;
    expect(p.size.width,
        moreOrLessEquals(t.getSize(tile).width - 2 * (1 + 16)));
    // NO CONFIRMATION / NUMBER: two lines, both whole.
    final lineTops = p
        .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 22))
        .map((b) => b.top.round())
        .toSet();
    expect(lineTops, hasLength(2));
  });

  testWidgets(
      'the two-line boxes stop growing at 1.5 x text size and so does the '
      'text in them: no line paints outside its box', (t) async {
    // The engine lays every line out at a whole number of pixels (a
    // 10.5 px label at 1.3 line height is 14 px a line, not 13.65), so
    // two lines may stand up to 1 px taller than their exact sum; that
    // part of a line holds no ink. Past the cap, unclamped, the text
    // would stand a whole line taller than its box.
    const rounding = 1.0;
    const statCaption = '16 still to arrive, 12 checked in';
    const heroCaption = '16 still to arrive, 12 checked in, 3 no-show';
    for (final scale in [1.0, 1.3, 1.5, 2.0, 3.0]) {
      final capped = math.min(scale, 1.5);
      await t.pumpWidget(_app(Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatCard(
                    width: 240,
                    label: 'No confirmation number',
                    value: '1',
                    caption: statCaption,
                    warn: true,
                    textLines: 2),
                SizedBox(height: 24),
                SizedBox(
                  width: 240,
                  child: HeroStat(
                      label: 'Arriving today',
                      value: '16',
                      caption: heroCaption,
                      captionLines: 2),
                ),
              ],
            ),
          ),
        ),
      )));
      expect(t.takeException(), isNull, reason: 'x $scale');
      for (final s in ['NO CONFIRMATION NUMBER', statCaption, heroCaption]) {
        final p = _paragraphs(t, s).single;
        // The text grows with the reader's setting up to 1.5 x, then
        // stops where its box stops.
        expect(p.textScaler.scale(10), moreOrLessEquals(10 * capped),
            reason: '"$s" at x $scale');
        expect(_textHeight(p), lessThanOrEqualTo(p.size.height + rounding),
            reason: '"$s" at x $scale');
      }
      // The label's second line never reaches the figure under it.
      final label = t.getRect(find.text('NO CONFIRMATION NUMBER'));
      final labelText =
          _textHeight(_paragraphs(t, 'NO CONFIRMATION NUMBER').single);
      expect(label.top + labelText,
          lessThan(t.getRect(find.text('1')).top),
          reason: 'x $scale');
      // The dot stays on the middle of the label's first line.
      expect(t.getRect(find.byKey(_warnDot)).center.dy,
          moreOrLessEquals(label.top + 10.5 * 1.3 * capped / 2, epsilon: 0.01),
          reason: 'x $scale');
      // The hero caption ends inside the tile, above its 1 px edge.
      final caption = t.getRect(find.text(heroCaption));
      final p = _paragraphs(t, heroCaption).single;
      expect(caption.top + _textHeight(p),
          lessThan(t.getRect(find.byType(HeroStat)).bottom - 1),
          reason: 'x $scale');
    }
  });

  // ── The small pieces ──────────────────────────────────────────────

  testWidgets('OpsFocusRing draws its 2 px edge on focus, and is not a stop '
      'of its own (S12)', (t) async {
    var opened = 0;
    await t.pumpWidget(_app(Center(
      child: OpsFocusRing(
        builder: (focused) => Material(
          key: const ValueKey('card'),
          color: cc.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: focused
                ? BorderSide(color: cc.ink500, width: 2)
                : BorderSide(color: cc.line),
          ),
          child: InkWell(
            onTap: () => opened++,
            child: const SizedBox(
                key: ValueKey('inside'), width: 200, height: 80),
          ),
        ),
      ),
    )));
    BorderSide edge() => (t.widget<Material>(find.byKey(const ValueKey('card')))
            .shape! as RoundedRectangleBorder)
        .side;
    expect(edge().width, 1);
    expect(edge().color, cc.line);

    // One Tab lands on the card's InkWell, not on the ring.
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    final ink = Focus.of(t.element(find.byKey(const ValueKey('inside'))));
    expect(ink.hasPrimaryFocus, isTrue);
    expect(edge().width, 2);
    expect(edge().color, cc.ink500);

    // It opens on Enter.
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(opened, 1);

    ink.unfocus();
    await t.pump();
    expect(edge().width, 1);
  });

  testWidgets(
      "OpsFocusRing: the card's own button is a separate stop, and the card "
      'draws no edge while the button holds the focus (5.10)', (t) async {
    var opened = 0;
    var pressed = 0;
    await t.pumpWidget(_app(Center(
      child: OpsFocusRing(
        builder: (focused) => Material(
          key: const ValueKey('card'),
          color: cc.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: focused
                ? BorderSide(color: cc.ink500, width: 2)
                : BorderSide(color: cc.line),
          ),
          child: InkWell(
            onTap: () => opened++,
            child: SizedBox(
              width: 240,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(key: ValueKey('info'), height: 60),
                  FilledButton(
                      onPressed: () => pressed++,
                      child: const Text('Assign driver')),
                ],
              ),
            ),
          ),
        ),
      ),
    )));
    double edge() => (t.widget<Material>(find.byKey(const ValueKey('card')))
            .shape! as RoundedRectangleBorder)
        .side
        .width;
    final card = Focus.of(t.element(find.byKey(const ValueKey('info'))));
    final button = Focus.of(t.element(find.text('Assign driver')));
    expect(button, isNot(same(card)));

    // Tab: the card, with its edge.
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(card.hasPrimaryFocus, isTrue);
    expect(edge(), 2);

    // Tab again: the button inside it, a stop of its own with the
    // theme's ring; the card's edge goes.
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(button.hasPrimaryFocus, isTrue);
    expect(edge(), 1);
    // Enter presses the button, not the card.
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect([opened, pressed], [0, 1]);

    // Shift+Tab: back on the card, which draws its edge again.
    await t.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await t.pump();
    expect(card.hasPrimaryFocus, isTrue);
    expect(edge(), 2);

    // The button again, then away from the card altogether.
    button.requestFocus();
    await t.pump();
    expect(edge(), 1);
    button.unfocus();
    await t.pump();
    expect(card.hasFocus, isFalse);
    expect(edge(), 1);
  });

  testWidgets('a two-line StatCard never breaks one long word', (t) async {
    // The Accounts tile on a 360 px phone read "OUTSTANDIN" over a "G".
    const word = TextSelection(baseOffset: 0, extentOffset: 11);
    for (final w in [190.0, 130.0, 110.0, 95.0]) {
      await t.pumpWidget(_app(Center(
        child: StatCard(
            width: w, label: 'Outstanding', value: 'Rs 45,000', textLines: 2),
      )));
      final p = _paragraphs(t, 'OUTSTANDING').single;
      expect({for (final b in p.getBoxesForSelection(word)) b.top},
          hasLength(1),
          reason: 'at $w');
      expect(p.didExceedMaxLines, isFalse, reason: 'at $w');
      final card = t.getRect(find.byType(StatCard)).deflate(16);
      final label = t.getRect(find.text('OUTSTANDING'));
      expect(card.expandToInclude(label), card, reason: 'at $w');
    }
  });

  testWidgets('OpsDetailRow draws a styled value, in DetailRow\'s look (S20)',
      (t) async {
    await t.pumpWidget(_app(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OpsDetailRow('Driver', 'None yet',
            valueStyle:
                TextStyle(fontWeight: FontWeight.w600, color: cc.warning)),
        const OpsDetailRow('Room', 'Triple × 1'),
        const DetailRow('Meal plan', 'Breakfast'),
        const OpsDetailRow('Nights', '  '),
      ],
    )));
    SelectableText value(String s) => t.widget<SelectableText>(
        find.byWidgetPredicate((w) => w is SelectableText && w.data == s));
    expect(value('None yet').style!.color, cc.warning);
    expect(value('None yet').style!.fontWeight, FontWeight.w600);
    expect(value('Triple × 1').style!.color, cc.textPrimary);
    // Same type and colour as DetailRow's unstyled value.
    expect(value('Triple × 1').style, value('Breakfast').style);
    // The value starts where DetailRow's does, 150 px in.
    expect(t.getTopLeft(find.byWidget(value('Triple × 1'))).dx,
        t.getTopLeft(find.byWidget(value('Breakfast'))).dx);
    // An empty value draws nothing, as DetailRow does.
    expect(find.text('Nights'), findsNothing);
    // On a phone the labels take less room, in both rows alike: the
    // styled value stood 54 px to the right of the others.
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    for (final w in [280.0, 360.0, 390.0, 430.0, 1366.0]) {
      t.view.physicalSize = Size(w, 800);
      await t.pump();
      expect(t.getTopLeft(find.byWidget(value('None yet'))).dx,
          t.getTopLeft(find.byWidget(value('Breakfast'))).dx,
          reason: 'at $w');
    }
  });

  testWidgets('OpsFlag keeps sentence case, 24 px high in its tone, never cut',
      (t) async {
    final semantics = t.ensureSemantics();
    await t.pumpWidget(_app(const Center(
      child: OpsFlag('Not marked: was due yesterday',
          tone: OpsTone.amber, icon: Icons.flag_outlined),
    )));
    expect(find.text('Not marked: was due yesterday'), findsOneWidget);
    expect(find.text('NOT MARKED: WAS DUE YESTERDAY'), findsNothing);
    expect(t.getSize(find.byType(OpsFlag)).height, 24);
    final text = t.widget<Text>(find.text('Not marked: was due yesterday'));
    expect(text.style!.color, cc.warning);
    expect(text.style!.fontSize, 12);
    expect(text.style!.fontWeight, FontWeight.w600);
    final ground = t
        .widget<DecoratedBox>(find
            .descendant(
                of: find.byType(OpsFlag), matching: find.byType(DecoratedBox))
            .first)
        .decoration as BoxDecoration;
    expect(ground.color, cc.warning.withValues(alpha: .09));
    expect(t.widget<Icon>(find.byIcon(Icons.flag_outlined)).size, 12);
    final icon = t.getRect(find.byIcon(Icons.flag_outlined));
    expect(t.getRect(find.text('Not marked: was due yesterday')).left - icon.right,
        moreOrLessEquals(6));

    // Squeezed narrower than its words, it shrinks them; nothing is cut.
    await t.pumpWidget(_app(const Center(
      child: SizedBox(
        width: 160,
        child: Align(
          alignment: Alignment.centerLeft,
          child: OpsFlag('Not marked: was due to leave on Wed 30 Dec',
              tone: OpsTone.grey, icon: Icons.flag_outlined),
        ),
      ),
    )));
    expect(t.takeException(), isNull);
    expect(_cut(t, 'Not marked: was due to leave on Wed 30 Dec'), isFalse);
    expect(t.getSize(find.byType(OpsFlag)).width, lessThanOrEqualTo(160));

    // In a parent of any width, and read out as told.
    await t.pumpWidget(_app(const Row(
      children: [
        OpsFlag('Starts in 1 h 40 min',
            tone: OpsTone.blue,
            icon: Icons.schedule,
            semanticsLabel: 'Starts in 1 hour 40 minutes'),
      ],
    )));
    expect(t.takeException(), isNull);
    expect(find.bySemanticsLabel('Starts in 1 hour 40 minutes'), findsOneWidget);
    expect(t.widget<Text>(find.text('Starts in 1 h 40 min')).style!.color,
        cc.info);
    semantics.dispose();
  });

  List<Widget> steps() => [
        StatusChip.followUp('1 Requested'),
        StatusChip.draft('2 Driver assigned'),
        StatusChip.sent('3 On the way'),
        StatusChip.sent('4 Picked up'),
        StatusChip.confirmed('5 Dropped'),
        StatusChip.confirmed('6 Completed'),
      ];
  List<Widget> whenNeeded() => [
        StatusChip.cancelled('Cancelled'),
        StatusChip.cancelled('No-show'),
      ];
  const sentence =
      'Every change is made by a staff member and is stamped with who and when.';

  testWidgets('OpsStatusBox paints cc.ink50 and hides the steps when told (S20)',
      (t) async {
    for (final dark in [false, true]) {
      _night(dark);
      await t.pumpWidget(_app(Padding(
        padding: const EdgeInsets.all(24),
        child: OpsStatusBox(
            sentence: sentence, steps: steps(), whenNeeded: whenNeeded()),
      )));
      final box = t
          .widget<Container>(find
              .descendant(
                  of: find.byType(OpsStatusBox),
                  matching: find.byType(Container))
              .first)
          .decoration as BoxDecoration;
      expect(box.color, cc.ink50);
      expect(find.text(sentence), findsOneWidget);
      expect(find.text('Status steps'), findsOneWidget);
      expect(find.text('When needed'), findsOneWidget);
      expect(find.byType(StatusChip), findsNWidgets(8));
      expect(find.text('›'), findsNWidgets(5), reason: 'between the six steps');
      expect(find.text('1 REQUESTED'), findsOneWidget);
      // The steps sit under the sentence, the "When needed" chips last.
      expect(t.getTopLeft(find.text('Status steps')).dy,
          greaterThan(t.getBottomLeft(find.text(sentence)).dy));
      expect(t.takeException(), isNull);

      await t.pumpWidget(_app(Padding(
        padding: const EdgeInsets.all(16),
        child: OpsStatusBox(
            sentence: sentence,
            steps: steps(),
            whenNeeded: whenNeeded(),
            showSteps: false),
      )));
      expect(find.text(sentence), findsOneWidget);
      expect(find.text('Status steps'), findsNothing);
      expect(find.text('When needed'), findsNothing);
      expect(find.byType(StatusChip), findsNothing);
      expect(find.text('›'), findsNothing);
    }
  });

  testWidgets('OpsLegendCard: the steps at the foot of a phone page',
      (t) async {
    _window(t, 390);
    await t.pumpWidget(_app(Padding(
      padding: const EdgeInsets.all(16),
      child: OpsLegendCard(steps: steps(), whenNeeded: whenNeeded()),
    )));
    expect(find.byType(AdminPanel), findsOneWidget);
    expect(find.text('Status steps'), findsOneWidget);
    expect(find.text('When needed'), findsOneWidget);
    expect(find.byType(StatusChip), findsNWidgets(8));
    expect(find.text('›'), findsNWidgets(5));
    expect(t.getTopLeft(find.text('When needed')).dy,
        greaterThan(t.getBottomLeft(find.text('Status steps')).dy));
    expect(t.takeException(), isNull);
  });

  testWidgets('OpsClockPill: its words, and what a screen reader hears',
      (t) async {
    final semantics = t.ensureSemantics();
    await t.pumpWidget(_app(const Center(
      child: OpsClockPill(saudi: '14:20', lahore: '16:20'),
    )));
    expect(find.text('Saudi time now 14:20 · Lahore 16:20'), findsOneWidget);
    expect(find.bySemanticsLabel('Saudi time 14:20, Lahore time 16:20'),
        findsOneWidget);
    expect(t.getSize(find.byType(OpsClockPill)).height, 40);
    expect(find.byIcon(Icons.schedule), findsOneWidget);
    final span = t
        .widget<Text>(find.text('Saudi time now 14:20 · Lahore 16:20'))
        .textSpan! as TextSpan;
    expect(span.style!.color, cc.textTertiary);
    expect(span.style!.fontSize, 13);
    final times = span.children!.cast<TextSpan>().where((s) => s.style != null);
    expect(times.map((s) => s.text), ['14:20', '16:20']);
    for (final s in times) {
      expect(s.style!.color, cc.textPrimary);
      expect(s.style!.fontWeight, FontWeight.w600);
      expect(s.style!.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
    // The phone form: the same words on the page ground, no pill.
    await t.pumpWidget(_app(const Center(
      child: OpsClockPill(saudi: '14:20', lahore: '16:20', plain: true),
    )));
    expect(find.text('Saudi time now 14:20 · Lahore 16:20'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(OpsClockPill), matching: find.byType(DecoratedBox)),
        findsNothing);
    semantics.dispose();
  });

  Future<void> openWith(WidgetTester t, Future<void> Function(BuildContext) open) async {
    await t.pumpWidget(_app(Builder(
      builder: (context) => Center(
        child: TextButton(
            onPressed: () => open(context), child: const Text('open')),
      ),
    )));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  testWidgets('the reason dialog refuses a missing reason and returns it '
      'trimmed', (t) async {
    String? result = 'unset';
    Future<void> open(BuildContext context) async {
      result = await showOpsReasonDialog(context,
          title: 'Cancel this trip?',
          message: 'The transport line on booking MF-BKG-261208-123450 is '
              'marked Cancelled, and no voucher can be issued for it.',
          actionLabel: 'Cancel trip',
          destructive: true);
    }

    await openWith(t, open);
    expect(find.text('Cancel this trip?'), findsOneWidget);
    expect(find.text('Reason (one short line)'), findsOneWidget);
    final field = t.widget<TextField>(find.byType(TextField));
    expect(field.autofocus, isTrue);
    expect(field.maxLength, 140);
    // The action is red; going back is a plain text button.
    expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Cancel trip'))
            .style!
            .backgroundColor!
            .resolve(<WidgetState>{}),
        cc.error);
    expect(find.widgetWithText(TextButton, 'Go back'), findsOneWidget);

    // Nothing written.
    await t.tap(find.text('Cancel trip'));
    await t.pump();
    expect(find.text('Write a short reason first.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    // Two letters and spaces.
    await t.enterText(find.byType(TextField), '  ab  ');
    await t.tap(find.text('Cancel trip'));
    await t.pump();
    expect(find.text('Write a short reason first.'), findsOneWidget);
    // The background does not close it.
    await t.tapAt(const Offset(4, 4));
    await t.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    // Enter presses the action, and the reason comes back trimmed.
    await t.enterText(
        find.byType(TextField), '  Customer moved the trip to 10 Dec.  ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(result, 'Customer moved the trip to 10 Dec.');

    // Go back returns nothing.
    await openWith(t, open);
    await t.tap(find.text('Go back'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(result, isNull);

    // Not destructive: the theme's own filled button.
    await openWith(t, (context) async {
      result = await showOpsReasonDialog(context,
          title: 'Move back to Driver assigned?',
          message: 'Use this to correct a wrong press. The reason is kept in '
              "the trip's history.",
          actionLabel: 'Move back');
    });
    expect(
        t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Move back')).style,
        isNull);
    await t.enterText(find.byType(TextField), 'Pressed by mistake');
    await t.tap(find.text('Move back'));
    await t.pumpAndSettle();
    expect(result, 'Pressed by mistake');
  });

  testWidgets('the note dialog refuses an empty headline and returns both '
      'parts trimmed', (t) async {
    ({String headline, String text})? result =
        (headline: 'unset', text: 'unset');
    Future<void> open(BuildContext context) async {
      result = await showOpsNoteDialog(context);
    }

    await openWith(t, open);
    expect(find.text('Add a note'), findsOneWidget);
    expect(find.text('Headline *'), findsOneWidget);
    expect(find.text('Details (optional)'), findsOneWidget);
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    final headline = t.widget<TextField>(fields.at(0));
    expect(headline.autofocus, isTrue);
    expect(headline.maxLength, 80);
    expect(headline.decoration!.hintText, 'For example: Flight delayed');
    final details = t.widget<TextField>(fields.at(1));
    expect(details.maxLength, 300);
    expect(details.minLines, 3);
    expect(details.maxLines, 3);

    await t.tap(find.text('Add note'));
    await t.pump();
    expect(find.text('Write a headline first.'), findsOneWidget);
    await t.enterText(fields.at(0), '   ');
    await t.tap(find.text('Add note'));
    await t.pump();
    expect(find.text('Write a headline first.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);

    await t.enterText(fields.at(0), '  Flight delayed ');
    await t.enterText(
        fields.at(1), '  Now arrives 15:35, was 14:05.\nPick-up moved.  ');
    await t.tap(find.text('Add note'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(result!.headline, 'Flight delayed');
    expect(result!.text, 'Now arrives 15:35, was 14:05.\nPick-up moved.');

    // A headline alone is enough.
    await openWith(t, open);
    await t.enterText(find.byType(TextField).at(0), 'Gate changed');
    await t.tap(find.text('Add note'));
    await t.pumpAndSettle();
    expect(result!.headline, 'Gate changed');
    expect(result!.text, '');

    await openWith(t, open);
    await t.tap(find.text('Go back'));
    await t.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets('the count pill, headers, empty column and group row',
      (t) async {
    _window(t, 1144);
    await t.pumpWidget(_app(Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        key: const ValueKey('page'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OpsTierHeader('Open trips', 7,
              'Earliest pick-up first. Press a trip to open it.'),
          const SizedBox(height: 16),
          const OpsTierHeader('Finished or closed', 5,
              'A dropped trip waits here until someone marks it completed.',
              hintBelow: true),
          const SizedBox(height: 16),
          SizedBox(
            width: 255,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const OpsColumnHeader(
                    title: 'Requested', count: 2, tone: OpsTone.amber, number: 1),
                const OpsColumnHeader(
                    title: 'Cancelled',
                    count: 0,
                    tone: OpsTone.red,
                    icon: Icons.close),
                OpsEmptyColumn(),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const OpsGroupRow('Not marked from an earlier day', 1),
        ],
      ),
    )));
    expect(t.takeException(), isNull);

    // The tier header: the hint at the right, or under the title.
    final page = t.getRect(find.byKey(const ValueKey('page')));
    final hint = t.getRect(
        find.text('Earliest pick-up first. Press a trip to open it.'));
    final title = t.getRect(find.text('Open trips'));
    expect(hint.right, moreOrLessEquals(page.right, epsilon: 1));
    expect(hint.center.dy, moreOrLessEquals(title.center.dy, epsilon: 2));
    final below = t.getRect(find.text(
        'A dropped trip waits here until someone marks it completed.'));
    final closed = t.getRect(find.text('Finished or closed'));
    expect(below.top, greaterThan(closed.bottom));
    expect(below.left, moreOrLessEquals(closed.left));
    expect(t.widget<Text>(find.text('Open trips')).style!.fontSize, 15);
    expect(t.widget<Text>(find.text('Open trips')).style!.fontWeight,
        FontWeight.w600);

    // The count pill: at least 24 x 22, on mist.
    final pill = find.byType(OpsCountPill).first;
    expect(t.getSize(pill).width, greaterThanOrEqualTo(24));
    expect(t.getSize(pill).height, greaterThanOrEqualTo(22));
    expect(
        (t
                .widget<DecoratedBox>(
                    find.descendant(of: pill, matching: find.byType(DecoratedBox)))
                .decoration as BoxDecoration)
            .color,
        cc.mist);

    // The column header: 36 high, the step number or an icon.
    expect(t.getSize(find.byType(OpsColumnHeader).first).height, 36);
    expect(find.text('1'), findsWidgets);
    expect(find.byIcon(Icons.close), findsOneWidget);

    // The empty column: 56 high, 'No trips'.
    expect(t.getSize(find.byType(OpsEmptyColumn)).height, 56);
    expect(find.text('No trips'), findsOneWidget);

    // The group row: the page ground, the count in a white pill.
    final row = t.widget<Container>(find
        .descendant(of: find.byType(OpsGroupRow), matching: find.byType(Container))
        .first);
    expect(row.color, cc.paper);
    expect(find.text('Not marked from an earlier day'), findsOneWidget);
  });

  testWidgets(
      'a column header\'s circle grows with the text size: its number is '
      'never cut and stays inside it (L5)', (t) async {
    Finder circleOf(Finder header) => find.descendant(
        of: header,
        matching: find.byWidgetPredicate((w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle));
    for (final scale in [1.0, 2.0]) {
      await t.pumpWidget(_app(Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Center(
            child: SizedBox(
              width: 255,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OpsColumnHeader(
                      title: 'Driver assigned',
                      count: 7,
                      tone: OpsTone.blue,
                      number: 2),
                  OpsColumnHeader(
                      title: 'Cancelled',
                      count: 0,
                      tone: OpsTone.red,
                      icon: Icons.close),
                ],
              ),
            ),
          ),
        ),
      )));
      expect(t.takeException(), isNull, reason: 'x $scale');
      final headers = find.byType(OpsColumnHeader);
      final circle = t.getRect(circleOf(headers.at(0)));
      // 22 x 22 at the normal size, in proportion above it.
      expect(circle.width, moreOrLessEquals(22 * scale), reason: 'x $scale');
      expect(circle.height, moreOrLessEquals(22 * scale), reason: 'x $scale');
      // An icon's circle grows with it, so the circles of a row match;
      // at the normal size the header is the design's 36.
      expect(t.getSize(circleOf(headers.at(1))), circle.size,
          reason: 'x $scale');
      if (scale == 1.0) {
        expect(t.getSize(headers.at(0)).height, 36);
        expect(t.getSize(headers.at(1)).height, 36);
      }

      // The number is laid out whole: its box holds all of its text,
      // and nothing of it is clipped.
      final p = _paragraphs(t, '2').single;
      final whole = TextPainter(
        text: p.text,
        textDirection: p.textDirection,
        textScaler: p.textScaler,
        maxLines: 1,
      )..layout();
      expect(p.textScaler.scale(10), moreOrLessEquals(10 * scale),
          reason: 'the number grows with the reader\'s setting');
      expect(whole.width, lessThanOrEqualTo(p.size.width), reason: 'x $scale');
      expect(whole.height, lessThanOrEqualTo(p.size.height),
          reason: 'x $scale');
      expect(p.didExceedMaxLines, isFalse, reason: 'x $scale');
      // And the circle holds the number: every corner of its line box
      // lies inside the circle.
      expect(circle.width, greaterThanOrEqualTo(whole.height),
          reason: 'x $scale');
      final number = t.getRect(find.text('2'));
      for (final corner in [
        number.topLeft,
        number.topRight,
        number.bottomLeft,
        number.bottomRight,
      ]) {
        expect((corner - circle.center).distance,
            lessThanOrEqualTo(circle.width / 2),
            reason: 'x $scale: $corner');
      }
      whole.dispose();
    }
  });

  testWidgets('the note and reason blocks', (t) async {
    await t.pumpWidget(_app(const Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        children: [
          OpsNoteBlock(
              headline: 'Flight delayed',
              text: 'Now arrives 15:35, was 14:05.',
              stamp: 'Sana K. · 13:50'),
          OpsNoteBlock(
              headline: 'Gate changed',
              text: '',
              stamp: 'Note by Omar F. · 9 Dec, 08:10'),
          OpsReasonBlock(
              title: 'Cancelled', text: 'Customer moved the trip to 10 Dec.'),
        ],
      ),
    )));
    expect(t.takeException(), isNull);
    expect(find.text('Note by Sana K. · 13:50'), findsOneWidget);
    expect(find.text('Note by Omar F. · 9 Dec, 08:10'), findsOneWidget);
    expect(find.textContaining('Note by Note by'), findsNothing);
    expect(t.widget<Text>(find.text('Flight delayed')).style!.color, cc.warning);
    expect(find.byIcon(Icons.warning_amber_outlined), findsNWidgets(2));
    expect(t.widget<Text>(find.text('Cancelled')).style!.color, cc.error);
    expect(find.text('Customer moved the trip to 10 Dec.'), findsOneWidget);
    // Blocks run across their parent.
    expect(t.getSize(find.byType(OpsReasonBlock)).width,
        t.getSize(find.byType(OpsNoteBlock).first).width);
  });

  testWidgets('the notice row and its button', (t) async {
    var pressed = 0;
    _window(t, 390);
    await t.pumpWidget(_app(Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OpsNoticeRow(
              '1 trip after midnight starts within 2 hours and has no driver.',
              actionLabel: 'Show tomorrow',
              onAction: () => pressed++),
          const OpsNoticeRow(
              'The board loaded its limit of 600 bookings. Trips of bookings '
              'that end after 9 Feb may be missing, including long packages '
              'travelling now. Search the Booking CRM if a trip is missing.'),
        ],
      ),
    )));
    expect(t.takeException(), isNull);
    expect(find.byIcon(Icons.warning_amber_outlined), findsNWidgets(2));
    await t.tap(find.text('Show tomorrow'));
    expect(pressed, 1);
    expect(find.byType(TextButton), findsOneWidget);
  });

  testWidgets('the dashed edge and the colours of the tones', (t) async {
    await t.pumpWidget(_app(Center(
      child: CustomPaint(
        key: const ValueKey('bar'),
        foregroundPainter: DashedRRectPainter(color: cc.warning),
        child: const SizedBox(width: 120, height: 28),
      ),
    )));
    expect(find.byKey(const ValueKey('bar')),
        paints..path(color: cc.warning)..path(color: cc.warning));
    expect(t.takeException(), isNull);
    final a = DashedRRectPainter(color: cc.warning);
    expect(a.shouldRepaint(DashedRRectPainter(color: cc.warning)), isFalse);
    expect(a.shouldRepaint(DashedRRectPainter(color: cc.lineStrong)), isTrue);
    expect(a.shouldRepaint(DashedRRectPainter(color: cc.warning, radius: 6)),
        isTrue);
    // A box too small for its radius, and no box at all, paint safely.
    await t.pumpWidget(_app(Center(
      child: CustomPaint(
        foregroundPainter: DashedRRectPainter(color: cc.lineStrong, radius: 40),
        child: const SizedBox(width: 6, height: 4),
      ),
    )));
    expect(t.takeException(), isNull);

    for (final dark in [false, true]) {
      _night(dark);
      expect(onFill(), dark ? cc.paper : Colors.white);
      expect([for (final tone in OpsTone.values) opsToneColor(tone)],
          [cc.warning, cc.textTertiary, cc.info, cc.success, cc.error]);
    }
  });

  test('ops_ui.dart imports no board logic and no providers', () {
    final src = File('lib/features/admin/ops/ops_ui.dart').readAsStringSync();
    final imports = RegExp(r"^import '([^']+)';", multiLine: true)
        .allMatches(src)
        .map((m) => m[1])
        .toList();
    // Flutter, the design tokens and the console's own widgets; no
    // board logic, no data, no providers.
    expect(imports, [
      'package:flutter/material.dart',
      '../../../core/design/console_palette.dart',
      '../../../core/design/tokens.dart',
      '../../../core/design/typography.dart',
      '../widgets/admin_ui.dart',
      '../widgets/console_hero.dart',
    ]);
    expect(RegExp(r'^import ', multiLine: true).allMatches(src).length, 7);
    expect(src, contains("import 'dart:math' as math;"));
    expect(src, isNot(contains('riverpod')));
    expect(src, isNot(contains('Provider')));
    expect(src, isNot(contains('\u2192')), reason: 'never the arrow glyph');
  });

  // ── The shared widgets at their defaults ──────────────────────────

  group('at the defaults of their new parameters, the shared widgets build '
      'exactly what they built at the branch point', () {
    for (final dark in [false, true]) {
      final when = dark ? 'at night' : 'by day';

      testWidgets('HeroStat, $when', (t) async {
        _night(dark);
        final cases = <(Widget, Widget)>[
          (
            const HeroStat(
                label: 'Cash & bank',
                value: 'Rs 120,813,000',
                caption: 'This month'),
            const BaselineHeroStat(
                label: 'Cash & bank',
                value: 'Rs 120,813,000',
                caption: 'This month'),
          ),
          (
            const HeroStat(label: 'Net profit', value: 'Rs 0'),
            const BaselineHeroStat(label: 'Net profit', value: 'Rs 0'),
          ),
          (
            const HeroStat(label: 'Awaiting decision', value: '7', caption: ''),
            const BaselineHeroStat(
                label: 'Awaiting decision', value: '7', caption: ''),
          ),
          (
            const HeroStat(
                key: ValueKey('a'),
                label: 'Total enquiries',
                value: '1,204',
                caption: 'a caption far too long to fit on one line of a tile'),
            const BaselineHeroStat(
                key: ValueKey('a'),
                label: 'Total enquiries',
                value: '1,204',
                caption: 'a caption far too long to fit on one line of a tile'),
          ),
        ];
        for (final (now, then) in cases) {
          for (final width in [240.0, 120.0]) {
            expect(await _treeOf(t, now, width: width),
                await _treeOf(t, then, width: width));
          }
        }
      });

      testWidgets('StatCard, $when', (t) async {
        _night(dark);
        final cases = <(Widget, Widget)>[
          (
            const StatCard(label: 'Total enquiries', value: '1,204'),
            const BaselineStatCard(label: 'Total enquiries', value: '1,204'),
          ),
          (
            StatCard(
                label: 'Net profit',
                caption: 'this month',
                value: 'Rs 120,813,000',
                icon: Icons.savings_outlined,
                color: cc.success),
            BaselineStatCard(
                label: 'Net profit',
                caption: 'this month',
                value: 'Rs 120,813,000',
                icon: Icons.savings_outlined,
                color: cc.success),
          ),
          (
            StatCard(
                key: const ValueKey('b'),
                label: 'Receivables',
                value: 'Rs 45,000',
                delta: '+12% vs last week',
                deltaTone: KpiDeltaTone.warn,
                caption: 'a caption far too long to fit on one line of a tile',
                onTap: () {},
                width: 173),
            BaselineStatCard(
                key: const ValueKey('b'),
                label: 'Receivables',
                value: 'Rs 45,000',
                delta: '+12% vs last week',
                deltaTone: KpiDeltaTone.warn,
                caption: 'a caption far too long to fit on one line of a tile',
                onTap: () {},
                width: 173),
          ),
        ];
        for (final (now, then) in cases) {
          // A bounded parent, and an unbounded one (a Wrap falls back
          // to 190).
          expect(await _treeOf(t, now, width: 200),
              await _treeOf(t, then, width: 200));
          expect(await _treeOf(t, Wrap(children: [now])),
              await _treeOf(t, Wrap(children: [then])));
        }
      });

      testWidgets('SegmentedFilter and SegmentedOption, $when', (t) async {
        _night(dark);
        // The quotation flow's B2C / B2B choice, as it is written there.
        expect(
            await _treeOf(
                t,
                SegmentedFilter(
                  options: const [
                    SegmentedOption('B2C — Direct customer'),
                    SegmentedOption('B2B — Travel agent'),
                  ],
                  selectedIndex: 1,
                  onChanged: (_) {},
                ),
                width: 600),
            await _treeOf(
                t,
                BaselineSegmentedFilter(
                  options: const [
                    BaselineSegmentedOption('B2C — Direct customer'),
                    BaselineSegmentedOption('B2B — Travel agent'),
                  ],
                  selectedIndex: 1,
                  onChanged: (_) {},
                ),
                width: 600));
        // Counts, every selection, and a phone track that scrolls.
        for (final selected in [0, 1, 2, 3]) {
          for (final width in [1000.0, 358.0]) {
            expect(
                await _treeOf(
                    t,
                    SegmentedFilter(
                      key: const ValueKey('c'),
                      options: const [
                        SegmentedOption('Drafts', count: 202),
                        SegmentedOption('Sent', count: 14),
                        SegmentedOption('Accepted'),
                        SegmentedOption('Every quotation in the system',
                            count: 1204, icon: null),
                      ],
                      selectedIndex: selected,
                      onChanged: (_) {},
                      compact: false,
                    ),
                    width: width),
                await _treeOf(
                    t,
                    BaselineSegmentedFilter(
                      key: const ValueKey('c'),
                      options: const [
                        BaselineSegmentedOption('Drafts', count: 202),
                        BaselineSegmentedOption('Sent', count: 14),
                        BaselineSegmentedOption('Accepted'),
                        BaselineSegmentedOption(
                            'Every quotation in the system',
                            count: 1204),
                      ],
                      selectedIndex: selected,
                      onChanged: (_) {},
                    ),
                    width: width),
                reason: 'selected $selected at $width');
          }
        }
      });
    }
  });

  // ── The two new SegmentedFilter abilities ─────────────────────────

  testWidgets('compact: four two-digit tabs whole on a phone (UX S10)',
      (t) async {
    const options = [
      SegmentedOption('Arrivals', count: 12),
      SegmentedOption('In house', count: 14),
      SegmentedOption('Departures', count: 12),
      SegmentedOption('All', count: 38),
    ];
    const labels = ['Arrivals  12', 'In house  14', 'Departures  12', 'All  38'];
    for (final w in [358.0, 328.0]) {
      for (final selected in [0, 2]) {
        _window(t, w + 32, 800);
        var chosen = selected;
        await t.pumpWidget(_app(Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatefulBuilder(
                builder: (context, setState) => SegmentedFilter(
                  compact: true,
                  options: options,
                  selectedIndex: chosen,
                  onChanged: (i) => setState(() => chosen = i),
                ),
              ),
            ],
          ),
        )));
        await t.pump();
        expect(t.takeException(), isNull);
        final track = t.getRect(find.byType(SegmentedFilter));
        expect(track.width, w);
        // Nothing scrolls inside it.
        expect(
            find.descendant(
                of: find.byType(SegmentedFilter),
                matching: find.byType(Scrollable)),
            findsNothing);
        for (final label in labels) {
          final p = _paragraphs(t, label).single;
          final shown = t.getRect(find.text(label));
          expect(p.didExceedMaxLines, isFalse, reason: '$label at W $w');
          expect(shown.left, greaterThanOrEqualTo(track.left));
          expect(shown.right, lessThanOrEqualTo(track.right));
          // Whole at W 358; at W 328 shrunk a little, never cut (the
          // shortest label shrinks most: All 38 to about 89 %).
          final scale = shown.width / p.size.width;
          if (w == 358) {
            expect(scale, moreOrLessEquals(1.0), reason: '$label at W $w');
          } else {
            expect(scale, greaterThan(0.85),
                reason: '$label at W $w drawn at $scale');
          }
        }
        // Each segment keeps the 44 px floor, and a tap still chooses.
        for (final label in labels) {
          final segment = find.ancestor(
              of: find.text(label), matching: find.byType(InkWell));
          expect(t.getSize(segment).height, greaterThanOrEqualTo(44));
        }
        await t.tap(find.text('All  38'));
        await t.pump();
        expect(chosen, 3);
      }
    }
  });

  testWidgets('SegmentedOption.icon: 16 px, 6 px before the label, in its '
      'colour', (t) async {
    var chosen = 0;
    await t.pumpWidget(_app(Center(
      child: StatefulBuilder(
        builder: (context, setState) => SegmentedFilter(
          options: const [
            SegmentedOption('Board', icon: Icons.view_kanban_outlined),
            SegmentedOption('List', icon: Icons.view_list_outlined),
            SegmentedOption('Calendar', icon: Icons.calendar_today_outlined),
          ],
          selectedIndex: chosen,
          onChanged: (i) => setState(() => chosen = i),
        ),
      ),
    )));
    final board = t.widget<Icon>(find.byIcon(Icons.view_kanban_outlined));
    expect(board.size, 16);
    expect(board.color, cc.textPrimary, reason: 'the chosen label colour');
    expect(t.widget<Icon>(find.byIcon(Icons.view_list_outlined)).color,
        cc.textSecondary);
    final gap = t.getTopLeft(find.text('Board')).dx -
        t.getTopRight(find.byIcon(Icons.view_kanban_outlined)).dx;
    expect(gap, moreOrLessEquals(6));
    expect(
        t.getCenter(find.byIcon(Icons.view_kanban_outlined)).dy,
        moreOrLessEquals(t.getCenter(find.text('Board')).dy, epsilon: 1));
    await t.tap(find.text('Calendar'));
    await t.pump();
    expect(chosen, 2);
    expect(t.widget<Icon>(find.byIcon(Icons.calendar_today_outlined)).color,
        cc.textPrimary);
    expect(t.takeException(), isNull);
  });
}

// ── The three widgets as they were at the branch point ──────────────
//
// Verbatim copies of HeroStat (console_hero.dart), StatCard
// (admin_ui.dart) and SegmentedOption / SegmentedFilter
// (console_components.dart) at 2f8aa30c, the commit the boards branch
// from, with only their names changed. The tests above prove that
// today's widgets, at the defaults of their new parameters, build
// exactly what these built.

/// One headline figure on the band: a small label, a large tabular
/// number and a quiet caption, on a pane of lighter glass.
class BaselineHeroStat extends StatelessWidget {
  const BaselineHeroStat({
    super.key,
    required this.label,
    required this.value,
    this.caption,
  });

  final String label;
  final String value;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    // The two fixed boxes below grow with the reader's text size, up
    // to one and a half times. At a fixed 14 and 30 px a larger text
    // setting changed nothing: the box shrank the text straight back.
    final scaler = MediaQuery.textScalerOf(context);
    double grown(double h) => math.min(scaler.scale(h), h * 1.5);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.heroTile,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.heroTileLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // A label is never cut short: on a narrow pane it shrinks a
          // little instead ("AWAITING DECI…" told nobody anything).
          // Both scaled boxes have a FIXED height: a FittedBox that
          // shrinks its child also shrinks itself, and two panes side
          // by side then ended at different heights.
          SizedBox(
            height: grown(14),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              // A stated line height that fits the 14 px box, so the
              // box only ever shrinks a label that is too WIDE.
              child: Text(label.toUpperCase(),
                  maxLines: 1,
                  style: AppType.eyebrow(color: AppColors.textOnDarkFaint)
                      .copyWith(
                          fontSize: 10.5, letterSpacing: 0.8, height: 1.3)),
            ),
          ),
          const SizedBox(height: 10),
          // A long rupee figure shrinks to fit its pane; it is never
          // cut off and never pushes the pane wider.
          SizedBox(
            height: grown(30),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  maxLines: 1,
                  style: AppType.price(color: AppColors.textOnDark)
                      .copyWith(fontSize: 30, height: 1)),
            ),
          ),
          if (caption case final String c when c.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(c,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: AppColors.textOnDarkFaint)
                    .copyWith(fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

/// KPI stat card for dashboard headers (the redesign spec's KpiTile).
///
/// The console's ONE KPI tile (layout restructure S-10): label +
/// tabular value + delta/caption. Width comes from the PARENT — wrap
/// in Expanded/SizedBox/Grid cell, or pass [width] explicitly. In an
/// unbounded parent (a Wrap or horizontal Row) it falls back to the
/// historical 190px so existing Wrap call sites keep their layout
/// until their screens adopt parent-driven widths.
class BaselineStatCard extends StatelessWidget {
  const BaselineStatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color,
    this.caption,
    this.delta,
    this.deltaTone = KpiDeltaTone.flat,
    this.onTap,
    this.width,
  });

  final String label;
  final String value;

  /// Optional since the redesign: the spec's tile is label + value +
  /// delta, and an icon on every tile turns a KPI row into a row of
  /// logos. Existing call sites that pass one are unaffected.
  final IconData? icon;

  /// Nullable so the DEFAULT can be resolved at build time. A default
  /// parameter value must be a compile-time constant, and the accent is
  /// no longer one — it depends on which brightness the console is in.
  final Color? color;
  final String? caption;

  /// The change line under the value ("+12% vs last week"), coloured
  /// by [deltaTone]. Null hides it.
  final String? delta;
  final KpiDeltaTone deltaTone;
  final VoidCallback? onTap;

  /// Explicit tile width. Null (the default) = parent-driven: fill a
  /// bounded parent, fall back to 190 in an unbounded one (Wrap/Row).
  final double? width;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? cc.gold600;
    return LayoutBuilder(builder: (context, constraints) {
      final tileWidth = width ??
          (constraints.hasBoundedWidth ? constraints.maxWidth : 190.0);
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          width: tileWidth,
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            // e1 — resting tile (S-1). `rest` is the public site's
            // marketing shadow; on the console it made every tile
            // float at the same height as everything else.
            boxShadow: AppShadows.e1,
          ),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              if (icon != null) ...[
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(icon, size: 17, color: color),
                ),
                const SizedBox(width: AppSpace.sm),
              ],
              Expanded(
                child: Text(label.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 10.5, letterSpacing: 1.1)),
              ),
            ]),
            const SizedBox(height: AppSpace.sm2),
            // One line, always: a large figure ("Rs 120,813,000")
            // wrapping inside its tile breaks the KPI row's rhythm —
            // the same defect class as the quotations-list Net Total
            // wrap. And never cut short: on a phone a seven-digit
            // rupee figure used to end in an ellipsis, which on a money
            // tile is a wrong number. It shrinks to fit instead, in a
            // box of fixed height so every tile in a row stays level.
            // The box grows with the reader's text size, up to one and
            // a half times; at a fixed 24 px a larger text setting was
            // shrunk straight back.
            SizedBox(
              height: MediaQuery.textScalerOf(context)
                  .scale(28)
                  .clamp(0.0, 28 * 1.5),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    softWrap: false,
                    style: AppType.h2().copyWith(
                        fontSize: 28,
                        height: 1,
                        fontFeatures: const [
                          FontFeature.tabularFigures()
                        ])),
              ),
            ),
            if (delta != null) ...[
              const SizedBox(height: 3),
              Text(delta!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: deltaTone.color)
                      .copyWith(
                          fontSize: 11.5, fontWeight: FontWeight.w600)),
            ],
            if (caption != null) ...[
              const SizedBox(height: 3),
              Text(caption!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 10.5)),
            ],
            ],
          ),
        ),
      );
    });
  }
}

/// One option in a [BaselineSegmentedFilter].
class BaselineSegmentedOption {
  const BaselineSegmentedOption(this.label, {this.count});

  final String label;

  /// Shown after the label in tertiary text when set ("Drafts 202").
  final int? count;
}

/// Pill-group filter: mist track, active = surface pill + shadow.
class BaselineSegmentedFilter extends StatelessWidget {
  const BaselineSegmentedFilter({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<BaselineSegmentedOption> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      // A filter with six long labels on a 390px phone scrolls
      // sideways inside its own track rather than clipping the last
      // option off the screen.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < options.length; i++) _pill(i),
          ],
        ),
      ),
    );
  }

  Widget _pill(int i) {
    final option = options[i];
    final selected = i == selectedIndex;
    final labelStyle = AppType.bodySmall(
      color: selected ? cc.textPrimary : cc.textSecondary,
    ).copyWith(
      fontSize: 13,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: option.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: selected ? null : () => onChanged(i),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: AnimatedContainer(
            duration: AppMotion.uiFast,
            curve: Curves.easeOut,
            // 44, not 40: the minimum tap target (app-web-design
            // §7.1, premium-design-master §10). At 40 the pill was
            // the smallest tappable thing in the console.
            constraints: const BoxConstraints(minHeight: 44),
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? cc.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              boxShadow: selected ? AppShadows.e1 : const <BoxShadow>[],
            ),
            child: Center(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: option.label, style: labelStyle),
                  if (option.count != null)
                    TextSpan(
                      text: '  ${option.count}',
                      style: labelStyle.copyWith(
                          color: cc.textTertiary,
                          fontWeight: FontWeight.w600),
                    ),
                ]),
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
