// The Hotel check-ins board (design 5.5-5.8, stream D), measured.
//
// What these pin:
//  - the sample hotel day (6.3) at every W of the boards' width list, by
//    day and at night: no overflow and no exception; the stays table
//    from W 1060 (weekdays from W 1125), cards below it, two across, one
//    across under W 608; every list of the day shown in turn; nothing
//    cut: no paragraph on the page ends short except a name of a person,
//    a hotel, a room or a meal plan, and then a tooltip holds it whole
//    (the console's own `didExceedMaxLines` check); the longest flag,
//    chip, stamp and pills drawn the same way; the widest stay dates
//    and booking number of a year, which shrink a little in the table's
//    fixed columns and never lose their last word; the phone tile
//    `NO CONFIRMATION NUMBER` whole on two lines at W 328 (L1), and the
//    four lists whole at W 358 and 328;
//  - what the board says and offers: the figures and their captions,
//    the group rows and the counts of the lists; the not-marked flag on
//    its own line under the row, grey at 02:30 PKT and amber at 03:30,
//    with the amber edge and the dark button at 03:30 only (data C9),
//    and the late check-in date amber at both times (1.9); `None yet`,
//    amber in the table on every stay with no number, a cancelled or
//    declined one too, which gets no edge and no warning chip (3.6.3);
//    dark and white buttons sized by their words; no button on
//    Departures for a stay nobody checked in (S13); the supplier pill
//    only for Draft and Waitlisted (S22); a press of `Mark checked in`
//    and what it writes; a press the real rules refuse because somebody
//    marked the stay first, naming who (Y32); a press still being
//    written keeps `Saving…`, and a row or card keeps the keyboard
//    focus, when the stays before it leave the list, at the table, two
//    across and one across; view only, and no
//    view-only line while the login loads; the scoped line for a Sales
//    login and none for the Hotels desk (C11, S15); the empty state of
//    every list; no check-in button on a future day; the day picker
//    ringing the Pakistan today; loading, the window's error, the
//    range's error and the range-full notice; the undated-lines notice;
//    the focus edge on a row and on a card;
//  - a day nobody leaves, at every W: the Leaving figure has no caption
//    and its tile keeps the empty caption box, level with the others
//    (L3 c, Y50);
//  - stays that come from invoices (D17), at every W: the agent or the
//    customer, the invoice number and the flag, whole; a stay from the
//    Booking CRM and one from an invoice on their day, once, with 300
//    newer bookings in the window; a change and a flag that arrive while
//    the board is open; several rows of one booking; the notice and
//    `Show them`; Board, List and Calendar under one band.
//
// The type is the real Inter (test/flutter_test_config.dart loads the
// bundled faces before any test runs), so a width measured here is the
// width staff see. The first test proves that. No overflow is ignored
// anywhere in this file.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/hotel_overview.dart';
import 'package:mavensfly/features/admin/ops/hotel_stay_card.dart';
import 'package:mavensfly/features/admin/ops/hotel_stays_list.dart';
import 'package:mavensfly/features/admin/ops/hotel_stays_table.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_plan.dart';
import 'package:mavensfly/features/admin/ops/ops_press.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/ops_ui.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';
import 'package:mavensfly/features/admin/ops/stay_list_logic.dart';
import 'package:mavensfly/features/admin/ops/stay_logic.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';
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

void _night() {
  setConsoleBrightness(true);
  addTearDown(() => setConsoleBrightness(false));
}

Widget _app(Widget body) => MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(body: body),
    );

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
}

/// 8 Dec 2026 on the Pakistan calendar, the sample day.
const _today = OpsDay(2026, 12, 8);

/// The board's day buttons with a day already picked.
class _PickedDay extends OpsDayPickNotifier {
  _PickedDay(this.day);

  final OpsDay day;

  @override
  OpsDayPick build() => OpsDayPick.picked(day);
}

/// The board for [me] at W [w], fed from a fake writer holding
/// [bookings] (the sample hotel day by default) at the instant [now]
/// (14:10 Lahore by default). [window] and [range] replace the two
/// sources when a test needs them loading or failing; [self] replaces
/// the login's own stream (one that never answers, for a login still
/// loading); [pick] opens the board on a picked day.
Future<FakeOpsWriter> _pump(
  WidgetTester t,
  double w, {
  StaffMember me = hotelsDesk,
  List<ConfirmedBooking>? bookings,
  DateTime? now,
  bool dark = false,
  double height = 3000,
  Stream<List<ConfirmedBooking>> Function(FakeOpsWriter fake)? window,
  Stream<OpsRangeResult> Function(FakeOpsWriter fake, String key)? range,
  OpsWriter Function(FakeOpsWriter fake)? writer,
  Stream<StaffMember?> Function()? self,
  OpsDay? pick,
  bool cards = false,
}) async {
  final clock = now ?? kHotelNow;
  final pane = _pane(w);
  _window(t, pane, height);
  if (dark) _night();
  final fake = FakeOpsWriter(bookings ?? sampleHotelDay(clock),
      clock: () => clock);
  await t.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      staffSelfProvider
          .overrideWith((ref) => self == null ? Stream.value(me) : self()),
      if (pick != null) hotelDayProvider.overrideWith(() => _PickedDay(pick)),
      staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
      confirmedBookingsProvider.overrideWith(
          (ref) => window == null ? fake.bookings : window(fake)),
      opsRangeBookingsProvider.overrideWith((ref, key) => range == null
          ? fake.bookings.map((l) => OpsRangeResult(l))
          : range(fake, key)),
      opsClockProvider.overrideWithValue(() => clock),
      opsWriterProvider
          .overrideWithValue(writer == null ? fake : writer(fake)),
    ],
    child: _app(SizedBox(width: pane, child: const HotelCheckinsSection())),
  ));
  await _settle(t);
  // The board opens as cards (owner, 22 Dec); the table tests below
  // press Table first, exactly as staff would.
  if (!cards &&
      find.byType(StaysTable).evaluate().isEmpty &&
      find.text('Table').evaluate().isNotEmpty) {
    // Through the toggle's own callback: a tap would leave keyboard
    // focus on the segment and disturb the focus tests.
    t
        .widget<SegmentedButton<bool>>(
            find.byKey(const ValueKey('stays-view')))
        .onSelectionChanged!({false});
    await _settle(t);
    await t.pump(const Duration(seconds: 1));
    await _settle(t);
  }
  return fake;
}

/// Every paragraph showing exactly [text].
Iterable<RenderParagraph> _paragraphs(String text) => find
    .text(text)
    .evaluate()
    .map((e) => e.findRenderObject())
    .whereType<RenderParagraph>();

/// Whether any copy of [text] on screen was cut short: the console's
/// own check (test/console_dashboards_test.dart, `_cut`).
bool _cut(String text) {
  final ps = _paragraphs(text).toList();
  expect(ps, isNotEmpty, reason: '"$text" is on screen');
  return ps.any((p) => p.didExceedMaxLines);
}

/// The words of a stay that may end in `…`: the names of people,
/// hotels, rooms and meal plans, and a confirmation number past its two
/// lines; anything else cut is a failure.
Set<String> _names(List<ConfirmedBooking> bookings) => {
      for (final s in allStays(bookings)) ...[
        s.guest,
        s.partyLine,
        s.hotel,
        s.room,
        s.mealPlan,
        s.confirmation,
        stayHotelCity(s),
      ],
    };

/// Nothing on the page is cut, except a name with its tooltip (6.1).
void _expectNothingCut(WidgetTester t, Set<String> names, String where) {
  final cut = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.findRenderObject();
    if (p is! RenderParagraph || !p.didExceedMaxLines) continue;
    final text = p.text.toPlainText();
    final tipped = find
        .ancestor(
            of: find.byElementPredicate((x) => identical(x, e)),
            matching: find.byType(Tooltip))
        .evaluate()
        .isNotEmpty;
    if (!names.contains(text) || !tipped) cut.add(text);
  }
  expect(cut, isEmpty, reason: 'cut at $where');
}

/// The row (table) or card of stay [key].
Finder _stay(String key) => find.byKey(ValueKey(key));

Finder _inStay(String key, Finder f) =>
    find.descendant(of: _stay(key), matching: f);

/// The press button of a stay, or nothing.
Finder _buttonOf(String key) => _inStay(
    key,
    find.byWidgetPredicate(
        (w) => w is FilledButton || w is OutlinedButton));

/// The bordered box of a table row: its amber edge and its focus frame.
Container _rowBox(WidgetTester t, String key) => t
    .widgetList<Container>(_inStay(key, find.byType(Container)))
    .firstWhere((c) {
  final d = c.decoration;
  return d is BoxDecoration &&
      d.border is Border &&
      (d.border! as Border).top.color == cc.line;
});

/// The switch of the four lists; the other one is Board, List, Calendar.
final _lists = find.byWidgetPredicate(
    (w) => w is SegmentedFilter && w.options.length == StayTab.values.length);

Future<void> _tapTab(WidgetTester t, String prefix) async {
  final tab = find.byWidgetPredicate((w) =>
      w is Text &&
      (w.textSpan?.toPlainText() ?? w.data ?? '').startsWith('$prefix  '));
  expect(tab, findsOneWidget, reason: prefix);
  await t.tap(tab);
  await _settle(t);
}

// The sample day's stays, by key.
const _imtiaz = 'MF-BKG-261130-123480#c1'; // not marked, due yesterday
const _hira = 'MF-BKG-261201-123481#c1'; // arriving, no confirmation no.
const _tariq = 'MF-BKG-261202-123482#c1'; // umrah, assigned to the editor
const _adeel = 'MF-BKG-261205-123485#c1'; // Draft
const _nadia = 'MF-BKG-261206-123486#c1'; // Waitlisted
const _bilal = 'MF-BKG-261207-123487#c1'; // checked in today by Sana K.
const _rehana = 'MF-BKG-261211-123491#c1'; // Hotels desk, leaving today
const _zubair = 'MF-BKG-261213-123493#c1'; // should have left yesterday
const _shazia = 'MF-BKG-261214-123494#c1'; // leaving today, never in

// ── Bookings for the longest words ──────────────────────────────────

/// Wednesday 6 January 2027, 14:10 Lahore.
final _laterNow = DateTime.utc(2027, 1, 6, 9, 10);

String _iso(DateTime t) => t.toUtc().toIso8601String();

BookingComponent _hotelLine({
  required String checkIn,
  String checkOut = '',
  ComponentStatus status = ComponentStatus.confirmed,
  required String hotel,
  String city = 'Makkah',
  String room = 'Double',
  int rooms = 1,
  String meal = 'Breakfast',
  String ref = '',
  int adults = 2,
}) {
  final inDay = OpsDay.tryParse(checkIn)!;
  final outDay = OpsDay.tryParse(checkOut);
  return BookingComponent(
    id: 'c1',
    kind: 'hotel',
    status: status,
    supplierName: hotel,
    supplierRef: ref,
    startAt: inDay.startUtc(5),
    endAt: outDay?.startUtc(5),
    fields: {
      'hotelName': hotel,
      'city': city,
      'roomType': room,
      'rooms': rooms,
      'adults': adults,
      'mealPlan': meal,
    },
  );
}

ConfirmedBooking _hotelBooking(
  String number,
  String customer,
  BookingComponent line, {
  BookingStage stage = BookingStage.confirmed,
  String dept = 'hotels',
  Map<String, dynamic> ops = const {},
}) =>
    ConfirmedBooking(
      number: number,
      stage: stage,
      customerName: customer,
      phone: '+92 300 0000000',
      dept: dept,
      components: [line],
      ops: ops,
      createdBy: 'omar.farooq@example.test',
      createdAt: DateTime.utc(2026, 12, 1, 9),
      updatedAt: DateTime.utc(2026, 12, 20, 9),
    ).rollUp(now: DateTime.utc(2026, 12, 20, 9));

/// `ops.c1` of a stay marked [status] at [at] by Sana K.
Map<String, dynamic> _marked(String status, String day, DateTime at,
    {Map<String, dynamic> more = const {}}) {
  final entry = {
    'action': status == 'checkedIn' ? 'checkIn' : 'checkOut',
    'from': status == 'checkedIn' ? 'confirmed' : 'checkedIn',
    'to': status,
    'at': _iso(at),
    'by': 'sana.khalid@example.test',
    'byName': 'Sana Khalid',
  };
  return {
    'c1': {
      'status': status,
      'day': day,
      'statusAt': _iso(at),
      'statusBy': 'sana.khalid@example.test',
      'statusByName': 'Sana Khalid',
      ...more,
      'history': [entry],
    },
  };
}

/// Stays that draw the longest words of each kind at [_laterNow]: the
/// long stay dates `Wed 30 Dec to Tue 12 Jan` (the widest of a year are
/// in late May: [_widest]), the longest flag `Not marked: was due to
/// leave on Wed 30 Dec` beside a supplier pill with a booking pill, the
/// longest stamp `by Sana K. · 30 Dec, 18:15`, the widest chip
/// `CHECKED OUT`, and long names.
List<ConfirmedBooking> _longest() => [
      _hotelBooking(
        'MF-BKG-261230-123450',
        'Muhammad Abdullah Khan',
        _hotelLine(
            checkIn: '2026-12-30',
            checkOut: '2027-01-12',
            hotel: 'Swissotel Al Maqam Makkah',
            room: 'Quadruple',
            rooms: 2,
            meal: 'Half board',
            ref: 'SWS-104233',
            adults: 8),
        stage: BookingStage.onHold,
        ops: _marked('checkedIn', '2026-12-30',
            DateTime.utc(2026, 12, 30, 13, 15),
            more: {'checkedInAt': _iso(DateTime.utc(2026, 12, 30, 13, 15))}),
      ),
      _hotelBooking(
        'MF-BKG-261225-123451',
        'Zainab Fatima Siddiqui',
        _hotelLine(
            checkIn: '2026-12-25',
            checkOut: '2026-12-30',
            status: ComponentStatus.waitlisted,
            hotel: 'Dar Al Iman InterContinental',
            city: 'Madinah',
            ref: 'DAI-30501'),
        stage: BookingStage.completed,
        ops: _marked('checkedIn', '2026-12-25',
            DateTime.utc(2026, 12, 25, 10),
            more: {'checkedInAt': _iso(DateTime.utc(2026, 12, 25, 10))}),
      ),
      _hotelBooking(
        'MF-BKG-261230-123452',
        'Hira Baig',
        _hotelLine(
            checkIn: '2027-01-06',
            checkOut: '2027-01-09',
            status: ComponentStatus.draft,
            hotel: 'Elaf Ajyad'),
      ),
      _hotelBooking(
        'MF-BKG-261230-123453',
        'Imtiaz Rana',
        _hotelLine(
            checkIn: '2026-12-30',
            checkOut: '2027-01-09',
            hotel: 'Dar Al Noor',
            room: 'Triple',
            ref: 'DAN-000002',
            adults: 3),
      ),
      _hotelBooking(
        'MF-BKG-270101-123454',
        'Javed Iqbal',
        _hotelLine(
            checkIn: '2027-01-01',
            checkOut: '2027-01-06',
            hotel: 'Anjum Hotel',
            ref: 'ANJ-88190'),
        ops: _marked('checkedOut', '2027-01-01',
            DateTime.utc(2027, 1, 6, 6),
            more: {
              'checkedInAt': _iso(DateTime.utc(2027, 1, 1, 9)),
              'checkedOutAt': _iso(DateTime.utc(2027, 1, 6, 6)),
            }),
      ),
      _hotelBooking(
        'MF-BKG-261230-123455',
        'Sana Ullah',
        _hotelLine(
            checkIn: '2027-01-06',
            checkOut: '2027-01-08',
            hotel: 'Hyatt Regency Makkah',
            ref: 'HYT-31003'),
        stage: BookingStage.cancelled,
      ),
    ];

/// Tuesday 25 May 2027, 14:10 Lahore.
final _mayNow = DateTime.utc(2027, 5, 25, 9, 10);

/// The widest words of the stays table's fixed columns, measured with
/// the bundled Inter over every check-in from December 2026 to December
/// 2027 and 1 to 21 nights; late May is the Hajj and Umrah peak. The
/// stay dates `20 May to 30 May` (109.6 px, W 1060-1124) and `Mon 24 May
/// to Wed 26 May` (170.8 px, W 1125 up), and the widest real booking
/// number `MF-BKG-260404-444444` (about 161.0 px at 13 px Inter, L16).
/// One stay is in house, the other nobody marked, so its
/// check-in date is amber 600.
List<ConfirmedBooking> _widest() => [
      _hotelBooking(
        'MF-BKG-260404-444444',
        'Imtiaz Rana',
        _hotelLine(
            checkIn: '2027-05-20',
            checkOut: '2027-05-30',
            hotel: 'Dar Al Noor',
            room: 'Triple',
            ref: 'DAN-000002',
            adults: 3),
        ops: _marked('checkedIn', '2027-05-20',
            DateTime.utc(2027, 5, 20, 9, 5),
            more: {'checkedInAt': _iso(DateTime.utc(2027, 5, 20, 9, 5))}),
      ),
      _hotelBooking(
        'MF-BKG-270410-123456',
        'Hira Baig',
        _hotelLine(
            checkIn: '2027-05-24',
            checkOut: '2027-05-26',
            hotel: 'Elaf Ajyad',
            ref: 'ELF-20077'),
      ),
    ];

/// Thursday 10 December 2026: two stays arrive, one is in house, and
/// nobody leaves, so the Leaving figure has no caption at all (L3 c);
/// its tile keeps the empty caption box (Y50). The longest labels of a
/// picked day: `ARRIVING ON 10 DEC`, `LEAVING ON 10 DEC`.
const _quietDay = OpsDay(2026, 12, 10);

List<ConfirmedBooking> _nobodyLeaves() => [
      _hotelBooking(
        'MF-BKG-261202-123460',
        'Muhammad Abdullah Khan',
        _hotelLine(
            checkIn: '2026-12-10',
            checkOut: '2026-12-14',
            hotel: 'Swissotel Al Maqam Makkah',
            room: 'Quadruple',
            rooms: 2,
            ref: 'SWS-104290',
            adults: 6),
      ),
      _hotelBooking(
        'MF-BKG-261203-123461',
        'Hira Baig',
        _hotelLine(
            checkIn: '2026-12-10',
            checkOut: '2026-12-13',
            status: ComponentStatus.requested,
            hotel: 'Elaf Ajyad'),
      ),
      _hotelBooking(
        'MF-BKG-261204-123462',
        'Imtiaz Rana',
        _hotelLine(
            checkIn: '2026-12-09',
            checkOut: '2026-12-12',
            hotel: 'Dar Al Noor',
            room: 'Triple',
            ref: 'DAN-000002',
            adults: 3),
      ),
    ];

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

  // ── The stays table's columns (5.6.1, pure) ──────────────────────

  group('stayColumnWidths', () {
    double sum(StayColumns c) =>
        c.guest + c.hotel + c.room + c.stay + c.confirmation + c.ref +
        c.status + c.action;

    test('fixed columns: Stay 124 (184 with weekdays), Booking ref 176, '
        'Status 132, Action 164 only for a login that can edit', () {
      for (final (weekday, action) in [
        (false, true),
        (true, true),
        (false, false),
        (true, false),
      ]) {
        final c = stayColumnWidths(1200, weekday: weekday, action: action);
        expect(c.stay, weekday ? 184 : 124);
        expect(c.ref, 176);
        expect(c.status, 132);
        expect(c.action, action ? 164 : 0);
      }
    });

    test('at their minimums they need 1,058 px with the edges and the row '
        'padding (1,118 with weekdays), so the table fits from W 1060 '
        '(and its weekdays from W 1125)', () {
      final narrow = stayColumnWidths(1032, weekday: false, action: true);
      expect([narrow.guest, narrow.hotel, narrow.room, narrow.confirmation],
          [120, 104, 104, 108]);
      expect(sum(narrow) + 24 + 2, 1058);
      final wide = stayColumnWidths(1092, weekday: true, action: true);
      expect([wide.guest, wide.hotel, wide.room, wide.confirmation],
          [120, 104, 104, 108]);
      expect(sum(wide) + 24 + 2, 1118);
      expect(sum(narrow) + 26, lessThanOrEqualTo(1060));
      expect(sum(wide) + 26, lessThanOrEqualTo(1125));
    });

    test('the width left over is shared in proportion to the flex 14, 14, '
        '12 and 10', () {
      // 500 px over the minimums: 10 px a flex unit.
      final c = stayColumnWidths(1532, weekday: false, action: true);
      expect(c.guest, moreOrLessEquals(120 + 140));
      expect(c.hotel, moreOrLessEquals(104 + 140));
      expect(c.room, moreOrLessEquals(104 + 120));
      expect(c.confirmation, moreOrLessEquals(108 + 100));
    });

    test('at every W of the table, with and without the Action column: no '
        'column under its minimum, and the row exactly as wide as its box',
        () {
      for (final w in const <double>[
        1060, 1064, 1065, 1070, 1124, 1125, 1144, 1624, //
      ]) {
        for (final action in [true, false]) {
          final inner = w - 2 - 24;
          final c = stayColumnWidths(inner, weekday: w > 1124, action: action);
          expect(c.guest, greaterThanOrEqualTo(120));
          expect(c.hotel, greaterThanOrEqualTo(104));
          expect(c.room, greaterThanOrEqualTo(104));
          expect(c.confirmation, greaterThanOrEqualTo(108));
          expect(sum(c), moreOrLessEquals(inner, epsilon: 1e-9),
              reason: 'W $w, action $action');
        }
      }
    });
  });

  test('the title and subtitle of every list, today and on another day '
      '(5.6.1)', () {
    const tomorrow = OpsDay(2026, 12, 9);
    final expected = {
      StayTab.arrivals: (
        'Arrivals',
        'Stays due to check in today, and any earlier stay that nobody has '
            'marked yet.',
        'Stays due to check in on Wednesday, 9 December.',
      ),
      StayTab.inHouse: (
        'In house',
        'Guests marked as checked in who have not checked out yet.',
        'Guests whose stay covers Wednesday, 9 December.',
      ),
      StayTab.departures: (
        'Departures',
        'Stays due to check out today, and any earlier stay that nobody has '
            'marked yet.',
        'Stays due to check out on Wednesday, 9 December.',
      ),
      StayTab.all: (
        'All stays',
        'Every stay that touches this day.',
        'Every stay that touches this day.',
      ),
    };
    for (final MapEntry(key: tab, value: (title, today, other))
        in expected.entries) {
      expect(stayTabHeading(tab, _today, _today),
          (title: title, subtitle: today));
      expect(stayTabHeading(tab, tomorrow, _today),
          (title: title, subtitle: other));
    }
    expect(kStayFootHint,
        'Press a stay to open it. No-show, Cancelled and Left early are '
        'chosen there.');
  });

  testWidgets(
      'the board opens as cards; a checked-out stay stays as a card '
      'with its tag (owner, 22 Dec)', (t) async {
    await _pump(t, 1144, cards: true);
    expect(find.byType(StayCard), findsWidgets);
    expect(find.byType(StaysTable), findsNothing);
    await _tapTab(t, 'Departures');
    // Javed Iqbal checked in and checked out: his card is still
    // there, tagged Checked out — the data did not disappear.
    const javed = 'MF-BKG-261212-123492#c1';
    expect(_stay(javed), findsOneWidget);
    expect(
        _inStay(javed, find.textContaining('CHECKED OUT', findRichText: true)),
        findsWidgets);
  });

  // ── Every width, by day and at night ─────────────────────────────

  for (final dark in [false, true]) {
    group(dark ? 'at night' : 'by day', () {
      for (final w in _widths) {
        testWidgets('W $w: the sample day, every list, nothing cut',
            (t) async {
          final sample = sampleHotelDay(kHotelNow);
          await _pump(t, w, dark: dark, bookings: sample);
          expect(t.takeException(), isNull);
          final names = _names(sample);

          // The table from W 1060, with weekdays from W 1125; cards
          // below it.
          if (w >= 1060) {
            expect(find.byType(StaysTable), findsOneWidget);
            expect(find.byType(StayCard), findsNothing);
            expect(find.text('Mon 7 Dec to Sat 12 Dec'),
                w > 1124 ? findsOneWidget : findsNothing);
            expect(find.text('7 Dec to 12 Dec'),
                w > 1124 ? findsNothing : findsOneWidget);
          } else {
            expect(find.byType(StaysTable), findsNothing);
            expect(find.byType(StayCard), findsWidgets);
            // Two across from W 608, one across on a phone: Hira Baig
            // (no confirmation number) first, then Adeel Shah.
            final first = t.getRect(_stay(_hira));
            final second = t.getRect(_stay(_adeel));
            if (w >= 608) {
              expect(second.top, moreOrLessEquals(first.top));
              expect(second.left, greaterThan(first.right));
            } else {
              expect(second.top, greaterThan(first.bottom));
              expect(first.width, moreOrLessEquals(w));
            }
          }

          // The figures: on the band from W 560, white tiles under it
          // below.
          expect(find.byType(w >= 560 ? HeroStat : StatCard),
              findsNWidgets(4));
          for (final s in [
            'ARRIVING TODAY',
            '6 still to arrive, 2 checked in',
            'IN HOUSE',
            '1 of them leave today',
            'LEAVING TODAY',
            '2 still to leave, 1 checked out',
            'NO CONFIRMATION NUMBER',
            '1 arriving',
          ]) {
            expect(_cut(s), isFalse, reason: '"$s" at W $w');
          }

          // The four lists whole, and the hint.
          for (final s in [
            'Arrivals  11',
            'In house  6',
            'Departures  4',
            'All  17',
            'Stays that need attention come first.',
          ]) {
            expect(_cut(s), isFalse, reason: '"$s" at W $w');
          }
          if (w <= 358) {
            final track = t.getRect(_lists);
            expect(track.width, moreOrLessEquals(w));
            for (final label in [
              'Arrivals  11',
              'In house  6',
              'Departures  4',
              'All  17',
            ]) {
              final p = _paragraphs(label).single;
              final shown = t.getRect(find.text(label));
              expect(shown.left, greaterThanOrEqualTo(track.left));
              expect(shown.right, lessThanOrEqualTo(track.right));
              final scale = shown.width / p.size.width;
              expect(scale, greaterThan(w == 358 ? 0.995 : 0.85),
                  reason: '$label at W $w drawn at $scale');
            }
          }

          // Flags, chips, numbers and buttons of the Arrivals list.
          for (final s in [
            'Not marked: was due yesterday',
            'Not marked: was due on Sun 6 Dec',
            'CONFIRMED',
            'RESERVED',
            'CHECKED IN',
            'CANCELLED',
            'SUPPLIER: DRAFT',
            'SUPPLIER: WAITLISTED',
            'MF-BKG-261130-123480',
            'MF-BKG-261202-123482',
            'Mark checked in',
            'Today',
            'Tomorrow',
            'Pick a date',
          ]) {
            expect(_cut(s), isFalse, reason: '"$s" at W $w');
          }
          expect(_cut(w >= 1060 ? 'None yet' : 'No confirmation number'),
              isFalse);
          _expectNothingCut(t, names, 'Arrivals, W $w');

          // The other three lists.
          for (final (tab, mustShow) in [
            ('In house', 'Not marked: was due to leave yesterday'),
            ('Departures', 'CHECKED OUT'),
            ('All', 'NO-SHOW'),
          ]) {
            await _tapTab(t, tab);
            expect(t.takeException(), isNull);
            expect(_cut(mustShow), isFalse, reason: '"$mustShow" at W $w');
            _expectNothingCut(t, names, '$tab, W $w');
          }
        });

        testWidgets('W $w: the longest words of each kind, nothing cut',
            (t) async {
          final longest = _longest();
          await _pump(t, w,
              dark: dark, bookings: longest, now: _laterNow);
          await _tapTab(t, 'All');
          expect(t.takeException(), isNull);
          for (final s in [
            'Not marked: was due to leave on Wed 30 Dec',
            'Not marked: was due on Wed 30 Dec',
            'SUPPLIER: WAITLISTED',
            'SUPPLIER: DRAFT',
            'BOOKING ON HOLD',
            'BOOKING COMPLETED',
            'BOOKING CANCELLED',
            'CHECKED OUT',
            'CHECKED IN',
            'CANCELLED',
            'MF-BKG-261230-123450',
            'MF-BKG-261225-123451',
          ]) {
            expect(_cut(s), isFalse, reason: '"$s" at W $w');
          }
          if (w >= 1060) {
            expect(
                _cut(w > 1124
                    ? 'Wed 30 Dec to Tue 12 Jan'
                    : '30 Dec to 12 Jan'),
                isFalse);
            // The longest stamp takes two lines, whole.
            final stamp = _paragraphs('by Sana K. · 30 Dec, 18:15').single;
            expect(stamp.didExceedMaxLines, isFalse);
          }
          _expectNothingCut(t, _names(longest), 'longest, W $w');
        });

        testWidgets(
            'W $w: the widest stay dates and booking number of a year are '
            'whole, a little smaller in the table at most', (t) async {
          final widest = _widest();
          await _pump(t, w, dark: dark, bookings: widest, now: _mayNow);
          await _tapTab(t, 'All');
          expect(t.takeException(), isNull);
          expect(_cut('MF-BKG-260404-444444'), isFalse,
              reason: 'the number at W $w');
          if (w >= 1060) {
            // The table's fixed columns: each is wider than its column,
            // shrinks by under 2 % and keeps its last word (`20 May to
            // 30` and `MF-BKG-260404-` were all a clipped line showed).
            for (final s in [
              w > 1124 ? 'Mon 24 May to Wed 26 May' : '20 May to 30 May',
              'MF-BKG-260404-444444',
            ]) {
              expect(_cut(s), isFalse, reason: '"$s" at W $w');
              final p = _paragraphs(s).single;
              final scale = t.getRect(find.text(s)).width / p.size.width;
              expect(scale, allOf(greaterThan(0.98), lessThan(1.0)),
                  reason: '"$s" at W $w drawn at $scale');
            }
          }
          _expectNothingCut(t, _names(widest), 'widest, W $w');
        });

        testWidgets(
            'W $w: a day nobody leaves: the Leaving tile keeps its empty '
            'caption box, level with the others, and nothing is cut (Y50)',
            (t) async {
          final quiet = _nobodyLeaves();
          await _pump(t, w, dark: dark, bookings: quiet, pick: _quietDay);
          expect(t.takeException(), isNull);
          expect(find.text('Thursday, 10 December 2026'), findsOneWidget);
          final tile = w >= 560 ? HeroStat : StatCard;
          expect(find.byType(tile), findsNWidgets(4));
          for (final s in [
            'ARRIVING ON 10 DEC',
            '2 still to arrive',
            'IN HOUSE',
            'none leave on 10 Dec',
            'LEAVING ON 10 DEC',
            'NO CONFIRMATION NUMBER',
            '1 arriving',
          ]) {
            expect(_cut(s), isFalse, reason: '"$s" at W $w');
          }

          // The Leaving tile holds its label and its 0 and no caption:
          // an empty caption box, which is intended, not cut (L3 c).
          final leaving = find.widgetWithText(tile, 'LEAVING ON 10 DEC');
          final words = [
            for (final e in find
                .descendant(of: leaving, matching: find.byType(RichText))
                .evaluate())
              (e.widget as RichText).text.toPlainText(),
          ]..removeWhere((s) => s.isEmpty);
          expect(words, ['LEAVING ON 10 DEC', '0']);
          // ... and stands as tall as the three tiles with a caption.
          final height = t.getSize(leaving).height;
          for (final label in [
            'ARRIVING ON 10 DEC',
            'IN HOUSE',
            'NO CONFIRMATION NUMBER',
          ]) {
            expect(t.getSize(find.widgetWithText(tile, label)).height,
                moreOrLessEquals(height, epsilon: 0.01),
                reason: '$label at W $w');
          }
          // Only the figure that needs somebody carries the dot.
          expect(
              find.descendant(
                  of: find.widgetWithText(tile, 'NO CONFIRMATION NUMBER'),
                  matching: find.byKey(const ValueKey('warn-dot'))),
              findsOneWidget);
          expect(find.byKey(const ValueKey('warn-dot')), findsOneWidget);

          // The lists of the picked day, whole.
          expect(
              find.text('Stays due to check in on Thursday, 10 December.'),
              w >= 1060 ? findsOneWidget : findsNothing);
          _expectNothingCut(t, _names(quiet), 'a day nobody leaves, W $w');
          await _tapTab(t, 'In house');
          expect(_cut('Staying on'), isFalse);
          _expectNothingCut(t, _names(quiet), 'In house, W $w');
          await _tapTab(t, 'Departures');
          expect(find.text('No departures on this day'), findsOneWidget);
          expect(find.text('No hotel stay checks out on Thursday, 10 December.'),
              findsOneWidget);
          _expectNothingCut(t, _names(quiet), 'Departures, W $w');
          expect(t.takeException(), isNull);
        });
      }
    });
  }

  testWidgets(
      'the phone tile NO CONFIRMATION NUMBER is whole on two lines at '
      'W 328, its amber dot in the padding (L1)', (t) async {
    await _pump(t, 328);
    final tile = find.widgetWithText(StatCard, 'NO CONFIRMATION NUMBER');
    expect(tile, findsOneWidget);
    final p = _paragraphs('NO CONFIRMATION NUMBER').single;
    expect(p.didExceedMaxLines, isFalse);
    // Two lines: taller than one line of its 10.5 px face.
    expect(p.size.height, greaterThan(20));
    expect(
        find.descendant(of: tile, matching: find.byKey(const ValueKey('warn-dot'))),
        findsOneWidget);
    // The other three tiles carry no dot.
    expect(find.byKey(const ValueKey('warn-dot')), findsOneWidget);
  });

  // ── What the board says ──────────────────────────────────────────

  testWidgets('the figures, the lists and the group rows of the sample day',
      (t) async {
    await _pump(t, 1144);
    // Arriving today: 8, six still to arrive and two checked in; one
    // stay with no confirmation number, with the band's amber dot.
    expect(
        find.descendant(
            of: find.widgetWithText(HeroStat, 'ARRIVING TODAY'),
            matching: find.text('8')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.widgetWithText(HeroStat, 'NO CONFIRMATION NUMBER'),
            matching: find.byKey(const ValueKey('warn-dot'))),
        findsOneWidget);
    expect(find.byKey(const ValueKey('warn-dot')), findsOneWidget);
    expect(find.text('Tuesday, 8 December 2026'), findsOneWidget);

    // The Arrivals list: its title and subtitle, the not-marked group
    // (today only), the day's arrivals, the closed ones.
    expect(find.text('Arrivals'), findsOneWidget);
    expect(
        find.text('Stays due to check in today, and any earlier stay that '
            'nobody has marked yet.'),
        findsOneWidget);
    final groups = t.widgetList<OpsGroupRow>(find.byType(OpsGroupRow));
    expect([for (final g in groups) '${g.title} ${g.count}'], [
      'Not marked from an earlier day 2',
      'Arriving today 8',
      'No-show or cancelled 1',
    ]);
    // Arriving today: no confirmation number first, then by city,
    // hotel and guest, then the ones already in by when they came.
    double top(String key) => t.getRect(_stay(key)).top;
    expect(top(_hira), lessThan(top(_adeel)));
    expect(top(_adeel), lessThan(top(_tariq)));
    expect(top(_tariq), lessThan(top(_bilal)));
    expect(find.text('Press a stay to open it. No-show, Cancelled and Left '
        'early are chosen there.'), findsOneWidget);

    await _tapTab(t, 'In house');
    expect(find.text('Guests marked as checked in who have not checked out '
        'yet.'), findsOneWidget);
    expect(
        [
          for (final g in t.widgetList<OpsGroupRow>(find.byType(OpsGroupRow)))
            '${g.title} ${g.count}'
        ],
        [
          'Not marked: should have left 1',
          'Leaving today 1',
          'Staying on 4',
        ]);

    await _tapTab(t, 'Departures');
    expect(
        [
          for (final g in t.widgetList<OpsGroupRow>(find.byType(OpsGroupRow)))
            '${g.title} ${g.count}'
        ],
        [
          'Not marked from an earlier day 1',
          'Leaving today 2',
          'Checked out 1',
        ]);
    // Never checked in first, then the ones in.
    expect(top(_shazia), lessThan(top(_rehana)));

    await _tapTab(t, 'All');
    expect(find.text('All stays'), findsOneWidget);
    expect(find.text('Every stay that touches this day.'), findsOneWidget);
    expect(
        [
          for (final g in t.widgetList<OpsGroupRow>(find.byType(OpsGroupRow)))
            '${g.title} ${g.count}'
        ],
        [
          'Not marked from an earlier day 3',
          'Arriving 8',
          'In house 2',
          'Leaving 2',
          'Closed 2',
        ]);
    expect(t.takeException(), isNull);
  });

  for (final (label, now, amber) in [
    ('02:30 PKT', DateTime.utc(2026, 12, 7, 21, 30), false),
    ('03:30 PKT', DateTime.utc(2026, 12, 7, 22, 30), true),
  ]) {
    testWidgets(
        'at $label the not-marked flag sits on its own line under the row, '
        '${amber ? 'amber, with the edge and a dark button' : 'grey, with no edge and a white button'}, '
        'and the check-in date is amber either way (data C9, 1.9)',
        (t) async {
      await _pump(t, 1144, now: now);
      const text = 'Not marked: was due yesterday';
      final flag = find.ancestor(
          of: _inStay(_imtiaz, find.text(text)), matching: find.byType(OpsFlag));
      expect(flag, findsOneWidget);
      expect(t.widget<OpsFlag>(flag).tone,
          amber ? OpsTone.amber : OpsTone.grey);
      expect(t.widget<OpsFlag>(flag).icon, Icons.flag_outlined);

      // Under every cell of the row, from the Stay column on.
      final flagRect = t.getRect(flag);
      for (final cell in ['Imtiaz Rana', '3 guests', 'CONFIRMED', 'DAN-000002',
          'MF-BKG-261130-123480']) {
        expect(flagRect.top,
            greaterThanOrEqualTo(t.getRect(_inStay(_imtiaz, find.text(cell))).bottom),
            reason: cell);
      }
      final stayCell =
          t.getRect(_inStay(_imtiaz, find.text('Mon 7 Dec to Sat 12 Dec')));
      expect(flagRect.left, moreOrLessEquals(stayCell.left));

      // The amber edge and the dark button only once it is overdue.
      final border = (_rowBox(t, _imtiaz).decoration! as BoxDecoration).border!
          as Border;
      expect(border.left.width, amber ? 3 : 0);
      if (amber) expect(border.left.color, cc.warning);
      final button = _buttonOf(_imtiaz);
      expect(button, findsOneWidget);
      expect(t.widget(button), amber ? isA<FilledButton>() : isA<OutlinedButton>());
      // The check-in date is amber, 600, at both times: the stay is not
      // marked on arrival (1.9, 5.6.1); only the flag's tone, the edge
      // and the button wait for 03:00 (3.6.3). The check-out date is not.
      final stay = t.widget<Text>(
          _inStay(_imtiaz, find.text('Mon 7 Dec to Sat 12 Dec')));
      final spans = (stay.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(spans.first.style!.color, cc.warning);
      expect(spans.first.style!.fontWeight, FontWeight.w600);
      expect(spans.last.style!.color, cc.textPrimary);

      // The same at the card size.
      await t.pumpWidget(const SizedBox.shrink());
      await _pump(t, 772, now: now);
      final cardFlag = find.ancestor(
          of: _inStay(_imtiaz, find.text(text)), matching: find.byType(OpsFlag));
      expect(t.widget<OpsFlag>(cardFlag).tone,
          amber ? OpsTone.amber : OpsTone.grey);
      expect(t.widget(_buttonOf(_imtiaz)),
          amber ? isA<FilledButton>() : isA<OutlinedButton>());
      final cardCheckIn = t.widget<Text>(_inStay(_imtiaz, find.text('Mon 7 Dec')));
      expect(cardCheckIn.style!.color, cc.warning);
      expect(cardCheckIn.style!.fontWeight, FontWeight.w600);
      expect(
          t.widget<Text>(_inStay(_imtiaz, find.text('Sat 12 Dec'))).style!.color,
          cc.textPrimary);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('None yet, dark and white buttons sized by their words, and '
      'the supplier pill only for Draft and Waitlisted', (t) async {
    await _pump(t, 1144);
    // Hira Baig has no confirmation number: an amber `None yet` in the
    // cell and the amber edge; her button stays white (3.6.5).
    final none = find.ancestor(
        of: _inStay(_hira, find.text('None yet')), matching: find.byType(OpsFlag));
    expect(t.widget<OpsFlag>(none).tone, OpsTone.amber);
    expect(
        ((_rowBox(t, _hira).decoration! as BoxDecoration).border! as Border)
            .left
            .width,
        3);
    expect(t.widget(_buttonOf(_hira)), isA<OutlinedButton>());
    expect(t.widget(_buttonOf(_imtiaz)), isA<FilledButton>());

    // Sized by their words, right-aligned in the 164 px action column.
    final words = t.getSize(_inStay(_imtiaz, find.text('Mark checked in')));
    final button = t.getRect(_buttonOf(_imtiaz));
    expect(button.width, moreOrLessEquals(words.width + 28, epsilon: 1));
    expect(button.width, lessThan(164 - 16));
    final row = t.getRect(_stay(_imtiaz));
    expect(button.right, moreOrLessEquals(row.right - 12 - 8, epsilon: 1));
    expect(button.height, greaterThanOrEqualTo(40));

    // The supplier pill only for Draft and Waitlisted (S22).
    expect(_inStay(_adeel, find.text('SUPPLIER: DRAFT')), findsOneWidget);
    expect(_inStay(_nadia, find.text('SUPPLIER: WAITLISTED')), findsOneWidget);
    expect(find.textContaining('ON REQUEST'), findsNothing);
    expect(find.textContaining('SUPPLIER:'), findsNWidgets(2));

    // Departures: a stay nobody checked in has no button (S13); the
    // checked-in ones do, dark when overdue.
    await _tapTab(t, 'Departures');
    expect(_stay(_shazia), findsOneWidget);
    expect(_buttonOf(_shazia), findsNothing);
    expect(_inStay(_shazia, find.text('Not marked: was due on Sun 6 Dec')),
        findsOneWidget);
    expect(t.widget(_buttonOf(_rehana)), isA<OutlinedButton>());
    expect(_inStay(_rehana, find.text('Mark checked out')), findsOneWidget);
    expect(t.widget(_buttonOf(_zubair)), isA<FilledButton>());

    // On a card: `None yet` is quiet text, and the warning is the chip
    // at the top.
    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 772);
    expect(_inStay(_hira, find.text('No confirmation number')), findsOneWidget);
    expect(_inStay(_hira, find.text('None yet')), findsOneWidget);
    expect(
        find.ancestor(
            of: _inStay(_hira, find.text('None yet')),
            matching: find.byType(OpsFlag)),
        findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'None yet is amber in the table on a cancelled or declined stay too; '
      'such a stay needs no number, so it gets no amber edge, no warning '
      'chip on its card and no count (1.9, 5.6.1, 3.6.3, 3.7)', (t) async {
    const cancelled = 'MF-BKG-261203-123463#c1';
    const declined = 'MF-BKG-261203-123464#c1';
    final closed = [
      _hotelBooking(
          'MF-BKG-261203-123463',
          'Saima Noor',
          _hotelLine(
              checkIn: '2026-12-08',
              checkOut: '2026-12-11',
              status: ComponentStatus.cancelled,
              hotel: 'Elaf Ajyad')),
      _hotelBooking(
          'MF-BKG-261203-123464',
          'Faisal Qureshi',
          _hotelLine(
              checkIn: '2026-12-08',
              checkOut: '2026-12-11',
              status: ComponentStatus.declined,
              hotel: 'Anjum Hotel')),
    ];
    await _pump(t, 1144, bookings: closed);
    for (final key in [cancelled, declined]) {
      final none = find.ancestor(
          of: _inStay(key, find.text('None yet')),
          matching: find.byType(OpsFlag));
      expect(t.widget<OpsFlag>(none).tone, OpsTone.amber, reason: key);
      expect(t.widget<OpsFlag>(none).icon, Icons.warning_amber_outlined);
      expect(
          ((_rowBox(t, key).decoration! as BoxDecoration).border! as Border)
              .left
              .width,
          0,
          reason: key);
    }
    expect(find.text('all stays have one'), findsOneWidget);

    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 772, bookings: closed);
    for (final key in [cancelled, declined]) {
      expect(_inStay(key, find.text('None yet')), findsOneWidget);
      expect(_inStay(key, find.text('No confirmation number')), findsNothing);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('Mark checked in sends the command, says so, and leaves '
      'updatedAt alone', (t) async {
    final fake = await _pump(t, 1144);
    final before = fake.rawDoc('MF-BKG-261130-123480')['updatedAt'];
    await t.tap(_buttonOf(_imtiaz));
    await _settle(t);
    final cmd = fake.commands.single;
    expect(cmd.action, OpsAction.stayCheckIn);
    expect(cmd.number, 'MF-BKG-261130-123480');
    expect(cmd.cid, 'c1');
    expect(cmd.expected, 'confirmed');
    expect(find.text('Checked in · 14:10'), findsOneWidget);
    final raw = fake.rawDoc('MF-BKG-261130-123480');
    expect(raw['updatedAt'], before, reason: 'an ops-only press');
    expect((raw['ops'] as Map)['c1']['status'], 'checkedIn');
    // The board follows the write: Imtiaz has arrived, so she leaves
    // the Arrivals list (her check-in day was yesterday) for In house.
    expect(_stay(_imtiaz), findsNothing);
    expect(find.text('In house  7'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a press that is refused, or denied, says so in plain words',
      (t) async {
    final fake = await _pump(t, 1144);
    fake.failNext = const OpsConflict('This stay changed while you were '
        'looking. It is now Checked in — Omar F. · 14:05. Nothing was saved.');
    await t.tap(_buttonOf(_imtiaz));
    await _settle(t);
    expect(
        find.text('This stay changed while you were looking. It is now '
            'Checked in — Omar F. · 14:05. Nothing was saved.'),
        findsOneWidget);
    ScaffoldMessenger.of(t.element(find.byType(HotelCheckinsSection)))
        .removeCurrentSnackBar();
    await _settle(t);
    fake.failNext = Exception('[cloud_firestore/permission-denied] no');
    await t.tap(_buttonOf(_imtiaz));
    await _settle(t);
    expect(find.text(kOpsDeniedText), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'a press on a stay somebody has just marked is refused by the real '
      'rules, naming who marked it and when (2.6, Y32)', (t) async {
    final fake = await _pump(t, 1144);
    final stay =
        allStays(fake.current).firstWhere((s) => s.key == _imtiaz);
    // Somebody else checks Imtiaz in; this screen has not redrawn yet, so
    // its button still offers the check-in.
    await fake.run(stayCommand(stay, StayAction.checkIn));
    await t.tap(_buttonOf(_imtiaz));
    await _settle(t);
    expect(fake.commands, hasLength(2));
    expect(fake.commands.last.expected, 'confirmed');
    expect(
        find.text('This stay changed while you were looking. It is now '
            'Checked in — Test U. · 14:10. Nothing was saved.'),
        findsOneWidget);
    // Nothing more was written: one timeline entry, the first press's.
    expect(fake.timeline('MF-BKG-261130-123480'), hasLength(1));
    // The board already shows the new state.
    expect(_stay(_imtiaz), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('while the login is still loading, nobody is called view only '
      'and no press is offered', (t) async {
    await _pump(t, 1144, self: () => const Stream<StaffMember?>.empty());
    expect(find.textContaining('View only'), findsNothing);
    expect(find.textContaining('You see the bookings of'), findsNothing);
    expect(find.text('Mark checked in'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('while a press is written its button reads Saving… and waits',
      (t) async {
    final gate = Completer<void>();
    final fake = await _pump(t, 1144,
        writer: (fake) => _SlowWriter(gate.future, fake));
    await t.tap(_buttonOf(_imtiaz));
    await t.pump();
    expect(_inStay(_imtiaz, find.text('Saving…')), findsOneWidget);
    expect(
        t.widget<FilledButton>(_buttonOf(_imtiaz)).onPressed, isNull);
    gate.complete();
    await _settle(t);
    expect(find.text('Saving…'), findsNothing);
    expect(fake.commands.single.action, OpsAction.stayCheckIn);
  });

  // A key only matches among siblings: every row and card is a keyed
  // child of one parent, so a stay leaving the list before it never
  // rebuilds it in a new place (the table, two across, one across).
  for (final w in const <double>[1144, 772, 358]) {
    testWidgets(
        'W $w: a press still being written keeps Saving… when the stay '
        'before it, or the whole group before it, leaves the list',
        (t) async {
      Future<(FakeOpsWriter, Completer<void>)> board() async {
        final gate = Completer<void>();
        final fake = await _pump(t, w,
            writer: (fake) => _SlowWriter(gate.future, fake));
        return (fake, gate);
      }

      // A colleague's press, written straight away.
      Future<void> colleagueChecksIn(FakeOpsWriter fake, String key) async {
        await fake.run(stayCommand(
            allStays(fake.current).firstWhere((s) => s.key == key),
            StayAction.checkIn));
        await t.pump();
        await t.pump();
      }

      void expectSaving(String key) {
        expect(_inStay(key, find.text('Saving…')), findsOneWidget,
            reason: '$key at W $w');
        expect(t.widget<ButtonStyleButton>(_buttonOf(key)).onPressed, isNull,
            reason: '$key at W $w');
      }

      // Shazia comes just before Imtiaz among the stays nobody marked:
      // above her, or beside her on the left.
      var (fake, gate) = await board();
      final shazia = t.getRect(_stay(_shazia));
      final imtiaz = t.getRect(_stay(_imtiaz));
      expect(
          shazia.top < imtiaz.top ||
              (shazia.top == imtiaz.top && shazia.left < imtiaz.left),
          isTrue,
          reason: 'Shazia $shazia, Imtiaz $imtiaz at W $w');
      await t.ensureVisible(_buttonOf(_imtiaz));
      await t.tap(_buttonOf(_imtiaz));
      await t.pump();
      expectSaving(_imtiaz);
      await colleagueChecksIn(fake, _shazia);
      expect(_stay(_shazia), findsNothing);
      expectSaving(_imtiaz);
      gate.complete();
      await _settle(t);
      expect(find.text('Checked in · 14:10'), findsOneWidget);
      expect(_stay(_imtiaz), findsNothing);

      // Hira Baig leads the next group; both stays before her leave the
      // list, and their group with them.
      await t.pumpWidget(const SizedBox.shrink());
      (fake, gate) = await board();
      await t.ensureVisible(_buttonOf(_hira));
      await t.tap(_buttonOf(_hira));
      await t.pump();
      expectSaving(_hira);
      await colleagueChecksIn(fake, _shazia);
      await colleagueChecksIn(fake, _imtiaz);
      expect(find.text('Not marked from an earlier day'), findsNothing);
      expectSaving(_hira);
      gate.complete();
      await _settle(t);
      expect(find.text('Saving…'), findsNothing);
      expect(
          fake.commands.where((c) => c.number == 'MF-BKG-261201-123481'),
          hasLength(1));
      expect(t.takeException(), isNull);
    });

    testWidgets(
        'W $w: a row or card keeps the keyboard focus when the stay before '
        'it leaves the list', (t) async {
      final fake = await _pump(t, w);
      FocusNode imtiaz() =>
          Focus.of(t.element(_inStay(_imtiaz, find.text('Imtiaz Rana'))));
      final node = imtiaz()..requestFocus();
      await t.pump();
      await t.pump();
      expect(node.hasPrimaryFocus, isTrue);
      await fake.run(stayCommand(
          allStays(fake.current).firstWhere((s) => s.key == _shazia),
          StayAction.checkIn));
      await t.pump();
      await t.pump();
      expect(_stay(_shazia), findsNothing);
      expect(imtiaz(), same(node), reason: 'the same row or card');
      expect(node.hasPrimaryFocus, isTrue);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('view only: no press button anywhere, and the line that says '
      'why', (t) async {
    await _pump(t, 1144, me: opsViewer);
    expect(find.text('View only — changes need "bookings.update".'),
        findsOneWidget);
    expect(find.text('Mark checked in'), findsNothing);
    expect(find.text('Action'), findsNothing);
    expect(
        find.descendant(
            of: find.byType(StaysTable),
            matching: find.byWidgetPredicate(
                (w) => w is FilledButton || w is OutlinedButton)),
        findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 358, me: opsViewer);
    expect(find.text('Mark checked in'), findsNothing);
    expect(find.byType(StayCard), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('a Sales login reads the scoped line and sees its stays only; '
      'the Hotels desk sees every stay and no line (C11, S15)', (t) async {
    const scopedLine = 'You see the bookings of Sales Department and the ones '
        'assigned to you. The figures count these only.';
    await _pump(t, 1144, me: opsViewer);
    expect(find.text(scopedLine), findsOneWidget);
    expect(find.text('Hira Baig'), findsOneWidget);
    expect(find.text('Tariq Mahmood'), findsNothing, reason: 'umrah');
    // Two not marked, five arriving, one cancelled: the Sales stays.
    expect(find.text('Arrivals  8'), findsOneWidget);

    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 1144, me: opsEditor);
    expect(find.text(scopedLine), findsOneWidget);
    expect(find.text('Tariq Mahmood'), findsOneWidget,
        reason: 'assigned to the editor');

    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 1144, me: hotelsDesk);
    expect(find.textContaining('You see the bookings of'), findsNothing);
    expect(find.text('Tariq Mahmood'), findsOneWidget);
    expect(find.text('Arrivals  11'), findsOneWidget);
    await _tapTab(t, 'In house');
    expect(find.text('Rehana Begum'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the empty state of every list, for the desk and for a scoped '
      'login', (t) async {
    await _pump(t, 1144, bookings: const []);
    for (final (tab, title, message) in [
      (
        'Arrivals',
        'No arrivals on this day',
        'No hotel stay checks in on Tuesday, 8 December, and no earlier stay '
            'is waiting to be marked.'
      ),
      ('In house', 'Nobody is in house', 'No guest is marked as checked in.'),
      (
        'Departures',
        'No departures on this day',
        'No hotel stay checks out on Tuesday, 8 December.'
      ),
      (
        'All',
        'No hotel stays on this day',
        'No hotel stay touches Tuesday, 8 December.'
      ),
    ]) {
      await _tapTab(t, tab);
      expect(find.text(title), findsOneWidget, reason: tab);
      expect(find.text(message), findsOneWidget, reason: tab);
      expect(find.byIcon(Icons.bed_outlined), findsOneWidget);
      expect(find.byType(StaysTable), findsNothing);
    }
    // The figures read 0 once loaded, never `—`.
    expect(find.text('—'), findsNothing);
    expect(find.text('0'), findsNWidgets(4));

    // Another day: In house says what covers it.
    await t.tap(find.text('Tomorrow'));
    await _settle(t);
    await _tapTab(t, 'In house');
    expect(find.text('No stay covers Wednesday, 9 December.'), findsOneWidget);

    // A scoped login reads what it can see.
    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 358, bookings: const [], me: opsEditor);
    expect(
        find.text('No hotel stay you can see checks in on Tuesday, 8 '
            'December, and no earlier stay is waiting to be marked.'),
        findsOneWidget);
    await _tapTab(t, 'Departures');
    expect(find.text('No hotel stay you can see checks out on Tuesday, 8 '
        'December.'), findsOneWidget);
    await _tapTab(t, 'All');
    expect(find.text('No hotel stay you can see touches Tuesday, 8 '
        'December.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a future day: arrivals with no check-in button, and the '
      "figures name the day", (t) async {
    final bookings = [
      ...sampleHotelDay(kHotelNow),
      _hotelBooking(
          'MF-BKG-261209-123499',
          'Waleed Anwar',
          _hotelLine(
              checkIn: '2026-12-09',
              checkOut: '2026-12-12',
              hotel: 'Elaf Kinda',
              ref: 'ELK-90099')),
    ];
    await _pump(t, 1144, bookings: bookings);
    await t.tap(find.text('Tomorrow'));
    await _settle(t);
    expect(find.text('ARRIVING TOMORROW'), findsOneWidget);
    expect(find.text('LEAVING TOMORROW'), findsOneWidget);
    expect(find.text('Wednesday, 9 December 2026'), findsOneWidget);
    expect(find.text('Stays due to check in on Wednesday, 9 December.'),
        findsOneWidget);
    const key = 'MF-BKG-261209-123499#c1';
    expect(_stay(key), findsOneWidget);
    expect(_buttonOf(key), findsNothing);
    expect(find.text('Mark checked in'), findsNothing);
    // No not-marked group on another day.
    expect(find.text('Not marked from an earlier day'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Pick a date rings the Pakistan today, and a picked tomorrow '
      'lights Tomorrow', (t) async {
    // 02:30 in Lahore on 8 Dec is still 7 Dec in UTC: the picker rings
    // the board's today, not the device's.
    final semantics = t.ensureSemantics();
    await _pump(t, 1144, now: DateTime.utc(2026, 12, 7, 21, 30));
    await t.tap(find.text('Pick a date'));
    await _settle(t);
    final picker = t.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.currentDate, DateTime(2026, 12, 8));
    expect(picker.initialDate, DateTime(2026, 12, 8));
    expect(picker.firstDate, DateTime(2026, 10, 9));
    expect(picker.lastDate, DateTime(2027, 12, 8));
    await t.tap(find.text('9'));
    await t.tap(find.text('OK'));
    await _settle(t);
    expect(find.text('ARRIVING TOMORROW'), findsOneWidget);
    expect(t.getSemantics(find.text('Tomorrow')),
        containsSemantics(isButton: true, isSelected: true));
    expect(t.getSemantics(find.text('Today')),
        containsSemantics(isButton: true, isSelected: false));
    expect(t.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('loading: the band reads — and Loading…, and the stays hold '
      'their place', (t) async {
    await _pump(t, 1144,
        window: (_) => const Stream<List<ConfirmedBooking>>.empty());
    expect(find.text('—'), findsNWidgets(4));
    expect(find.text('Loading…'), findsNWidgets(4));
    expect(find.text('ARRIVING TODAY'), findsOneWidget);
    expect(find.byType(ConsoleTableSkeleton), findsOneWidget);
    expect(find.byType(StaysTable), findsNothing);
    expect(find.byKey(const ValueKey('warn-dot')), findsNothing);
    // The lists carry no count yet.
    expect(find.text('Arrivals'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 300));
  });

  testWidgets("the window's error: the stays' error with Try again",
      (t) async {
    var asked = 0;
    await _pump(t, 1144, window: (_) {
      asked++;
      return Stream.error(Exception('offline'));
    });
    expect(find.text('Could not load the stays'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(4));
    final before = asked;
    await t.tap(find.text('Try again'));
    await _settle(t);
    expect(asked, greaterThan(before));
    expect(t.takeException(), isNull);
  });

  testWidgets("the range's error and the range-full notice", (t) async {
    var asked = 0;
    await _pump(t, 1144, range: (fake, key) {
      asked++;
      return Stream.error(Exception('index building'));
    });
    expect(
        find.text('Could not load the stays of older bookings: Exception: '
            'index building. The board shows only the bookings changed most '
            'recently.'),
        findsOneWidget);
    // The window's stays still show.
    expect(find.text('Imtiaz Rana'), findsOneWidget);
    final before = asked;
    await t.tap(find.text('Try again'));
    await _settle(t);
    expect(asked, greaterThan(before));

    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 1144,
        range: (fake, key) => fake.bookings.map((l) => OpsRangeResult(l,
            full: true, lastEnd: DateTime.utc(2027, 2, 14, 12))));
    expect(
        find.text('The board loaded its limit of 600 bookings. Stays of '
            'bookings that end after 14 Feb may be missing, including long '
            'packages travelling now. Search the Booking CRM if a stay is '
            'missing.'),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('hotel lines with no check-in date are counted under the '
      'stays', (t) async {
    final undated = ConfirmedBooking(
      number: 'MF-BKG-261208-123498',
      customerName: 'Owais Kareem',
      dept: 'hotels',
      components: const [
        BookingComponent(id: 'c1', kind: 'hotel', status: ComponentStatus.confirmed),
      ],
      updatedAt: DateTime.utc(2026, 12, 7, 9),
    );
    await _pump(t, 1144, bookings: [...sampleHotelDay(kHotelNow), undated]);
    expect(
        find.text('1 hotel stay on live bookings has no check-in date, so no '
            'day shows it. Add the date in the Booking CRM.'),
        findsOneWidget);
  });

  testWidgets('on a phone: the steps move to the legend at the foot',
      (t) async {
    await _pump(t, 358);
    expect(find.byType(OpsLegendCard), findsOneWidget);
    expect(find.text('Status steps'), findsOneWidget);
    expect(
        t.widget<OpsStatusBox>(find.byType(OpsStatusBox)).showSteps, isFalse);
    expect(
        find.text('A status changes only when a member of staff presses the '
            'button, or takes the stay off its invoice. Nothing changes by '
            'itself when a date passes.'),
        findsOneWidget);
    expect(t.widget<SegmentedFilter>(_lists).compact, isTrue);
    // Phone buttons are 44 high.
    expect(t.getSize(_buttonOf(_imtiaz)).height, greaterThanOrEqualTo(44));
    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 1144);
    expect(find.byType(OpsLegendCard), findsNothing);
    expect(t.widget<OpsStatusBox>(find.byType(OpsStatusBox)).showSteps, isTrue);
    expect(find.text('When needed'), findsOneWidget);
  });

  testWidgets('focus shows on a row and on a card (S12)', (t) async {
    await _pump(t, 1144);
    final ink = Focus.of(t.element(_inStay(_imtiaz, find.text('Imtiaz Rana'))));
    expect(_rowBox(t, _imtiaz).foregroundDecoration, isNull);
    ink.requestFocus();
    await t.pump();
    await t.pump();
    final frame = _rowBox(t, _imtiaz).foregroundDecoration! as BoxDecoration;
    expect((frame.border! as Border).top.width, 2);
    expect((frame.border! as Border).top.color, cc.ink500);
    // The row's own button is a separate stop: the frame goes with it.
    Focus.of(t.element(_inStay(_imtiaz, find.text('Mark checked in'))))
        .requestFocus();
    await t.pump();
    await t.pump();
    expect(_rowBox(t, _imtiaz).foregroundDecoration, isNull);

    await t.pumpWidget(const SizedBox.shrink());
    await _pump(t, 772);
    BorderSide side() => (t
            .widget<Material>(find
                .descendant(of: _stay(_hira), matching: find.byType(Material))
                .first)
            .shape! as RoundedRectangleBorder)
        .side;
    expect(side().width, 1.5, reason: 'flagged: no confirmation number');
    Focus.of(t.element(_inStay(_hira, find.text('Hira Baig')))).requestFocus();
    await t.pump();
    await t.pump();
    expect(side().width, 2);
    expect(side().color, cc.ink500);
    expect(t.takeException(), isNull);
  });

  testWidgets('a row and a card are each one node for a screen reader, and '
      'open on a tap', (t) async {
    final semantics = t.ensureSemantics();
    await _pump(t, 1144);
    final label = staySpokenSummary(
        allStays(sampleHotelDay(kHotelNow)).firstWhere((s) => s.key == _imtiaz),
        stayFlags(
            allStays(sampleHotelDay(kHotelNow))
                .firstWhere((s) => s.key == _imtiaz),
            todayPk: _today,
            alarmDay: _today));
    expect(
        label,
        'Imtiaz Rana, 3 guests, Dar Al Noor, Makkah, check-in Monday 7 '
        'December, not marked, was due yesterday, Confirmed. Press to open.');
    expect(find.bySemanticsLabel(label), findsOneWidget);
    await t.tap(_inStay(_imtiaz, find.text('Imtiaz Rana')));
    await _settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Open booking'), findsOneWidget);
    semantics.dispose();
  });

  // ── Stays that come from invoices (D17) ──────────────────────────

  /// The board on Sunday 10 January 2027 with [bookings] in the range and
  /// [window] in the window, as streams.
  Future<void> invoices(
    WidgetTester t,
    double w, {
    List<ConfirmedBooking>? bookings,
    Stream<List<ConfirmedBooking>>? live,
    List<ConfirmedBooking>? window,
    bool dark = false,
    double height = 3000,
  }) =>
      _pump(t, w,
          now: kInvoiceNow,
          dark: dark,
          height: height,
          window: (_) => Stream.value(window ?? const []),
          range: (_, _) => (live ?? Stream.value(bookings ?? sampleInvoiceDay()))
              .map(OpsRangeResult.new));

  for (final (w, dark) in [
    for (final w in _widths) (w, false),
    for (final w in [1144.0, 1060.0, 984.0, 608.0, 358.0, 328.0]) (w, true),
  ]) {
    testWidgets(
        'W $w${dark ? ' at night' : ''}: stays from invoices: agent or '
        'customer, invoice number and flag, nothing cut', (t) async {
      final sample = sampleInvoiceDay();
      await invoices(t, w, bookings: sample, dark: dark, height: 6000);
      expect(t.takeException(), isNull);
      const long = 'MF-BKG-270104-100033#inv1';
      Finder on(String key, String text) => _inStay(key, find.text(text));
      expect(
          on(long, 'Agent: Second Sample Travel and Tours International '
              '(Private) Limited'),
          findsOneWidget);
      for (final s in [
        'MF-INV-270104-100033',
        'Invoice MF-INV-270104-100033 now says: check-out 20 Jan 2027 · '
            'rooms 3',
        '3 stays do not match their invoice.',
        'Show them',
        'Board',
        'List',
        'Calendar',
      ]) {
        expect(_cut(s), isFalse, reason: '"$s" at W $w');
      }
      // The customer is the guest: said once.
      expect(on('MF-BKG-270103-100022#inv1', 'Customer: Bilal Sample'),
          findsNothing);
      final names = _names(sample);
      _expectNothingCut(t, names, 'Arrivals, W $w');
      for (final (tab, mustShow) in [
        ('In house', 'Taken off invoice MF-INV-270104-100044'),
        ('Departures', 'MF-INV-270104-100055'),
        ('All', 'MF-INV-270102-100011'),
      ]) {
        await _tapTab(t, tab);
        expect(t.takeException(), isNull);
        expect(_cut(mustShow), isFalse, reason: '"$mustShow" at W $w');
        _expectNothingCut(t, names, '$tab, W $w');
      }
      for (final e in find.byType(Scrollable).evaluate()) {
        final s = (e as StatefulElement).state as ScrollableState;
        if (axisDirectionToAxis(s.axisDirection) == Axis.horizontal) {
          expect(s.position.maxScrollExtent, 0, reason: 'sideways at W $w');
        }
      }
    });
  }

  for (final invoice in [true, false]) {
    testWidgets('a phone with large letters: the booking number of a card is '
        'whole, ${invoice ? 'with an invoice under it' : 'alone'}', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      if (invoice) {
        await invoices(t, 328, bookings: sampleInvoiceDay(), height: 9000);
      } else {
        await _pump(t, 328,
            bookings: _nobodyLeaves(),
            pick: _quietDay,
            height: 9000,
            cards: true);
      }
      expect(t.takeException(), isNull);
      expect(
          _cut(invoice ? 'MF-BKG-270103-100022' : 'MF-BKG-261202-123460'),
          isFalse);
    });
  }

  testWidgets('a stay from the Booking CRM and one from an invoice are on the '
      'board on their day, once, though 300 newer bookings fill the window',
      (t) async {
    final fromCrm = _hotelBooking(
        'MF-BKG-261220-100165',
        'Noor Sample',
        _hotelLine(
            checkIn: '2027-01-10',
            checkOut: '2027-01-12',
            hotel: 'Sample Towers',
            ref: 'HCN-1651'));
    final fromInvoice = invoiceBooking('MF-BKG-261220-100176',
        names: 'Pari Sample',
        checkIn: '2027-01-10',
        checkOut: '2027-01-12',
        ref: 'HCN-1762');
    final newer = [
      for (var i = 0; i < 300; i++)
        _hotelBooking(
            'MF-BKG-270109-${300010 + i * 10}',
            'Later Sample',
            _hotelLine(
                checkIn: '2027-03-01',
                checkOut: '2027-03-04',
                hotel: 'Sample Towers',
                ref: 'HCN-1')),
    ];
    await invoices(t, 984,
        bookings: [fromCrm, fromInvoice], window: newer);
    expect(_stay('MF-BKG-261220-100165#c1'), findsOneWidget);
    expect(_stay('MF-BKG-261220-100176#inv1'), findsOneWidget);
    expect(find.text('Arrivals  2'), findsOneWidget);
    // Both can be marked there and then.
    expect(_buttonOf('MF-BKG-261220-100165#c1'), findsOneWidget);
    expect(_buttonOf('MF-BKG-261220-100176#inv1'), findsOneWidget);
    // Nobody was asked for the invoice's stay yet: no pill says so.
    expect(find.text('SUPPLIER: DRAFT'), findsNothing);
  });

  testWidgets('what changes on the invoice shows while the board is open: '
      'dates, rooms, guests', (t) async {
    final live = StreamController<List<ConfirmedBooking>>();
    addTearDown(live.close);
    ConfirmedBooking stay({
      String checkIn = '2027-01-10',
      String names = 'Adeel Sample\nSana Sample',
      String rooms = '2',
      String adults = '4',
      String children = '1',
    }) =>
        invoiceBooking('MF-BKG-270102-100011',
            checkIn: checkIn,
            checkOut: '2027-01-15',
            names: names,
            rooms: rooms,
            adults: adults,
            children: children);
    const key = 'MF-BKG-270102-100011#inv1';
    live.add([stay()]);
    await invoices(t, 984, live: live.stream);
    expect(_inStay(key, find.text('Quad × 2')), findsOneWidget);
    expect(_inStay(key, find.text('5 guests')), findsOneWidget);

    live.add([
      stay(names: 'Hina Sample', rooms: '3', adults: '3', children: '0')
    ]);
    await _settle(t);
    expect(_stay(key), findsOneWidget);
    expect(_inStay(key, find.text('Hina Sample')), findsOneWidget);
    expect(_inStay(key, find.text('Quad × 3')), findsOneWidget);
    expect(_inStay(key, find.text('3 guests')), findsOneWidget);

    // Moved to the 14th: gone from today, still in the bookings.
    live.add([stay(checkIn: '2027-01-14')]);
    await _settle(t);
    expect(_stay(key), findsNothing);
    expect(find.text('Arrivals  0'), findsOneWidget);
  });

  testWidgets('a guest in the hotel is flagged, not moved; the flag goes when '
      'the desk types the date itself, and the notice with it', (t) async {
    final live = StreamController<List<ConfirmedBooking>>();
    addTearDown(live.close);
    ConfirmedBooking stay(String checkOut, {Map<String, dynamic>? kept}) =>
        invoiceBooking('MF-BKG-270104-100033',
            names: 'Sana Sample',
            checkIn: '2027-01-10',
            checkOut: checkOut,
            kept: kept ?? const {},
            ops: checkedInOps(
                '2027-01-10', DateTime.utc(2027, 1, 10, 8, 40)));
    const key = 'MF-BKG-270104-100033#inv1';
    const flag = 'Invoice MF-INV-270104-100033 now says: check-out 20 Jan '
        '2027';
    live.add([stay('2027-01-18')]);
    await invoices(t, 984, live: live.stream);
    expect(find.byType(StayMismatchFlag), findsNothing);
    expect(find.byType(OpsNoticeRow), findsNothing);

    live.add([
      stay('2027-01-18', kept: {
        'says': {'checkOut': '2027-01-20'},
      })
    ]);
    await _settle(t);
    expect(_inStay(key, find.text(flag)), findsOneWidget);
    expect(_inStay(key, find.text('Mon 18 Jan')), findsOneWidget);
    expect(_inStay(key, find.text('CHECKED IN')), findsOneWidget);
    expect(find.text('1 stay does not match its invoice.'), findsOneWidget);
    final style = t
        .widget<Text>(_inStay(key, find.text(flag)))
        .style!;
    expect(style.color, opsToneColor(OpsTone.amber));

    // The desk typed the 20th on the booking; the server's note is still
    // there until the next save.
    live.add([
      stay('2027-01-20', kept: {
        'says': {'checkOut': '2027-01-20'},
      })
    ]);
    await _settle(t);
    expect(_inStay(key, find.text('Wed 20 Jan')), findsOneWidget);
    expect(find.text(flag), findsNothing);
    expect(find.byType(OpsNoticeRow), findsNothing);

    // The invoice lost the stay: red, and still in the hotel.
    live.add([
      stay('2027-01-20', kept: {'gone': 'cancelled', 'kept': 'desk'})
    ]);
    await _settle(t);
    const gone = 'Invoice MF-INV-270104-100033 was cancelled';
    expect(_inStay(key, find.text(gone)), findsOneWidget);
    expect(_inStay(key, find.text('CHECKED IN')), findsOneWidget);
    expect(t.widget<Text>(_inStay(key, find.text(gone))).style!.color,
        opsToneColor(OpsTone.red));
  });

  testWidgets('one booking with two rooms rows on one day: both rows, each '
      'with its own guests; an invoice raised from a booking adds none',
      (t) async {
    final a = invoiceBooking('MF-BKG-270108-100154',
        id: 'inv1',
        names: 'Tahira Sample',
        checkIn: '2027-01-10',
        checkOut: '2027-01-14',
        roomType: 'Quad',
        rooms: '2',
        adults: '6',
        children: '0');
    final b = invoiceBooking('MF-BKG-270108-100154',
        id: 'inv2',
        names: 'Umer Sample',
        checkIn: '2027-01-10',
        checkOut: '2027-01-14',
        roomType: 'Triple',
        rooms: '1',
        adults: '3',
        children: '0');
    // As stored: the console never writes what the server keeps.
    ConfirmedBooking stored(
            ConfirmedBooking b, Map<String, dynamic> invoiceStays) =>
        ConfirmedBooking.fromMap(
            b.number, {...b.toMap(), 'invoiceStays': invoiceStays});
    final both = stored(
        a.copyWith(components: [...a.components, ...b.components]),
        {...a.invoiceStays, ...b.invoiceStays});
    // The desk's own stay, on an invoice raised from the booking: the
    // server keeps only a note beside it.
    final own = stored(
        _hotelBooking(
                'MF-BKG-270108-100187',
                'Vania Sample',
                _hotelLine(
                    checkIn: '2027-01-10',
                    checkOut: '2027-01-12',
                    hotel: 'Sample Towers',
                    ref: 'HCN-1871'))
            .copyWith(invoiceNumber: 'MF-INV-270108-100187'),
        {
          'c1': {
            'invoice': 'MF-INV-270108-100187',
            'doc': 'doc-187',
            'from': 'booking',
            'at': 0,
          },
        });
    await invoices(t, 984, bookings: [both, own]);
    expect(find.text('Arrivals  3'), findsOneWidget);
    expect(_inStay('MF-BKG-270108-100154#inv1', find.text('6 guests')),
        findsOneWidget);
    expect(_inStay('MF-BKG-270108-100154#inv1', find.text('Quad × 2')),
        findsOneWidget);
    expect(_inStay('MF-BKG-270108-100154#inv2', find.text('3 guests')),
        findsOneWidget);
    expect(_inStay('MF-BKG-270108-100154#inv2', find.text('Triple × 1')),
        findsOneWidget);
    expect(_stay('MF-BKG-270108-100187#c1'), findsOneWidget);
    expect(
        _inStay('MF-BKG-270108-100187#c1',
            find.text('MF-INV-270108-100187')),
        findsOneWidget);
  });

  testWidgets('Show them, a finger high, opens the List on the stays that do '
      'not match', (t) async {
    await invoices(t, 358, height: 6000);
    final press = find.widgetWithText(TextButton, 'Show them');
    expect(t.getSize(press).height, greaterThanOrEqualTo(44));
    await t.tap(press);
    await _settle(t);
    expect(find.byType(HotelListControls), findsOneWidget);
    expect(
        [
          for (final c in t.widgetList<StayCard>(find.byType(StayCard)))
            c.stay.mismatch.isNotEmpty,
        ],
        [true, true, true]);
    expect(find.text('3 stays'), findsOneWidget);
  });

  testWidgets('Board, List and Calendar, by touch or keyboard: the band '
      'stays, and the Board keeps its own parts', (t) async {
    for (final w in [1144.0, 358.0]) {
      await t.pumpWidget(const SizedBox.shrink());
      await invoices(t, w, height: 6000);
      final views = find.byWidgetPredicate(
          (x) => x is SegmentedFilter && x.options.length == 3);
      expect(t.widget<SegmentedFilter>(views).selectedIndex, 0);
      void expectBand() {
        expect(find.byType(OpsBand), findsOneWidget);
        expect(find.byType(w >= 560 ? HeroStat : StatCard), findsNWidgets(4));
        expect(find.text('Tomorrow'), findsOneWidget);
      }

      void expectBoard(Matcher there) {
        expect(find.byType(OpsStatusBox), there);
        expect(_lists, there);
        expect(find.text('Stays that need attention come first.'), there);
      }

      expectBand();
      expectBoard(findsOneWidget);
      for (final (label, view) in [
        ('List', HotelListControls),
        ('Calendar', HotelOverview),
      ]) {
        final tab = find.descendant(of: views, matching: find.text(label));
        Focus.of(t.element(tab)).requestFocus();
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await _settle(t);
        expect(find.byType(view), findsOneWidget, reason: '$label, W $w');
        expectBand();
        expectBoard(findsNothing);
      }
      await t.tap(find.descendant(of: views, matching: find.text('Board')));
      await _settle(t);
      expectBoard(findsOneWidget);
      expect(find.byType(w >= 1060 ? StaysTable : StayCard), findsWidgets);
      expect(t.takeException(), isNull);
    }
  });

  test('a stay from an invoice, read out', () {
    final stays = {
      for (final s in allStays(sampleInvoiceDay()))
        s.booking.number.substring(14): s,
    };
    const today = OpsDay(2027, 1, 10);
    String read(String n, {bool reason = false}) => staySpokenSummary(
        stays[n]!, stayFlags(stays[n]!, todayPk: today, alarmDay: today),
        reason: reason);
    expect(
        read('100033'),
        'Muhammad Abdullah Khan Sample, agent Second Sample Travel and Tours '
        'International (Private) Limited, 5 guests, Sample Clock Tower '
        'Residences and Conference Centre, Makkah, check-in Sunday 10 '
        'January, invoice MF-INV-270104-100033 now says check-out 20 Jan '
        '2027, rooms 3, Checked in. Press to open.');
    expect(
        read('100110', reason: true),
        'Zubair Sample, agent Sample Agency, 5 guests, Sample Towers, '
        'Makkah, check-in Tuesday 12 January, Cancelled, Taken off invoice '
        'MF-INV-270106-100110. Press to open.');
    expect(read('100110'), isNot(contains('Taken off')));
    for (final s in stays.values) {
      expect(read(s.booking.number.substring(14), reason: true),
          isNot(contains(RegExp('[›·]'))));
    }
    expect(mismatchCount(stays.values.toList(), today), 3);
  });
}

/// A writer that holds every write until [gate] opens.
class _SlowWriter implements OpsWriter {
  _SlowWriter(this.gate, this.fake);

  final Future<void> gate;
  final FakeOpsWriter fake;

  @override
  Future<void> run(OpsCommand cmd) async {
    await gate;
    await fake.run(cmd);
  }

  @override
  Future<void> editDrivers(DriversEdit edit) => fake.editDrivers(edit);
}
