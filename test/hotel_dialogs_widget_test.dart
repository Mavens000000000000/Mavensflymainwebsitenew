// The Hotel check-ins dialogs (design 5.7, stream D), measured.
//
// What these pin:
//  - the stay dialog at every W of the boards' width list, by day and
//    at night, with the early check-out question and the left-early
//    dialog opened from it: no overflow, nothing cut;
//  - the presses the stay dialog offers for every step (2.4, 3.6.5):
//    Reserved and Confirmed, a future check-in, Checked in, Checked out,
//    No-show, Left early, a board cancel that can be undone and one that
//    cannot, a form cancel, a supplier's refusal, a cancelled booking,
//    and a view-only login; `Open booking` always;
//  - the amber check-in date of a stay nobody marked (1.9, 5.7.1);
//  - a stay on the Departures list that nobody checked in, checked in
//    and then out from its dialog, which follows each press live (S13);
//  - the early check-out question and its three answers (5.7.4);
//  - the left-early dialog: its date limits, its reason, what it
//    writes (5.7.3, Y26);
//  - every undo with its own words, the cancel and the no-show with
//    their reasons, the notes, the history and the marked moments (Y28),
//    a rescheduled stay (C14), a stay no longer on the board, a refused
//    press, the main button's `Saving…`, and a press that still says
//    how it went after its dialog was closed (it runs with the board,
//    Y33);
//  - a stay that comes from an invoice (D17): every fact in its order,
//    the invoice's payment in one word for a login that may see invoices
//    and no request for one that may not, why the machine left it
//    standing or cancelled it, the board's presses and the booking's
//    changes as one history, what is read when it opens, and a stay of
//    the List's older dates.
//
// The type is the real Inter (test/flutter_test_config.dart loads the
// bundled faces before any test runs), so a width measured here is the
// width staff see. The first test proves that. No overflow is ignored
// anywhere in this file.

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
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_plan.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/ops_ui.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';
import 'package:mavensfly/features/admin/ops/stay_logic.dart';
import 'package:mavensfly/features/admin/ops/stay_reads.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';

import 'support/fake_ops_writer.dart';
import 'support/ops_sample_days.dart';

// ── Helpers ───────────────────────────────────────────────────────────

/// The boards' width list (design 6.1), in W.
const List<double> _widths = [
  1144, 1125, 1124, 1070, 1065, 1064, 1060, 1059, 985, 984, //
  976, 925, 924, 772, 608, 607, 560, 559, 358, 328,
];

/// The pane that gives W (design 6.3).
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

/// Lets the data arrive and a dialog finish coming or going.
Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

/// The board for [me] at W [w], on the sample hotel day plus [more],
/// at [now] (14:10 Lahore on 8 Dec 2026 by default).
Future<FakeOpsWriter> _pump(
  WidgetTester t, {
  double w = 1144,
  StaffMember me = hotelsDesk,
  List<ConfirmedBooking> more = const [],
  bool dark = false,
  OpsWriter Function(FakeOpsWriter fake)? writer,
  DateTime? now,
}) async {
  final clock = now ?? kHotelNow;
  final pane = _pane(w);
  _window(t, pane);
  if (dark) _night();
  final fake = FakeOpsWriter([...sampleHotelDay(clock), ...more],
      clock: () => clock);
  await t.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
      confirmedBookingsProvider.overrideWith((ref) => fake.bookings),
      opsRangeBookingsProvider.overrideWith(
          (ref, key) => fake.bookings.map((l) => OpsRangeResult(l))),
      opsClockProvider.overrideWithValue(() => clock),
      opsWriterProvider
          .overrideWithValue(writer == null ? fake : writer(fake)),
    ],
    child: _app(SizedBox(width: pane, child: const HotelCheckinsSection())),
  ));
  await _settle(t);
  return fake;
}

Future<void> _tapTab(WidgetTester t, String prefix) async {
  final tab = find.byWidgetPredicate((w) =>
      w is Text &&
      (w.textSpan?.toPlainText() ?? w.data ?? '').startsWith('$prefix  '));
  expect(tab, findsOneWidget, reason: prefix);
  // Cards are the board's shape since 1df39cb5 and a returned stay
  // keeps its card, so the board runs taller than the window: a stay
  // opened far down leaves the tab row scrolled off the top, where a
  // tap lands on nothing. Scroll it back into view first, as a user
  // would.
  await t.ensureVisible(tab);
  await t.pump();
  await t.tap(tab);
  await _settle(t);
}

/// Opens the stay dialog of [key] from its row or card, on [tab].
Future<void> _open(WidgetTester t, String key, {String tab = 'Arrivals'}) async {
  await _tapTab(t, tab);
  final row = find.byKey(ValueKey(key));
  expect(row, findsOneWidget, reason: '$key on $tab');
  final guest = find.descendant(
      of: row,
      matching: find.byWidgetPredicate((w) =>
          w is Text && w.style?.fontWeight == FontWeight.w600 &&
          w.data != null &&
          w.data!.isNotEmpty));
  await t.ensureVisible(guest.first);
  await t.tap(guest.first);
  await _settle(t);
  expect(find.byType(StayDialog), findsOneWidget);
}

Finder _inDialog(Finder f) =>
    find.descendant(of: find.byType(StayDialog), matching: f);

Future<void> _close(WidgetTester t) async {
  await t.tap(_inDialog(find.text('Close')));
  await _settle(t);
  expect(find.byType(StayDialog), findsNothing);
}

Future<void> _press(WidgetTester t, String label) async {
  final f = _inDialog(find.text(label));
  expect(f, findsOneWidget, reason: label);
  await t.ensureVisible(f);
  await t.tap(f);
  await _settle(t);
}

/// Types [reason] in the open reason dialog and presses [action].
Future<void> _giveReason(WidgetTester t, String action,
    {String reason = 'Desk confirmed it'}) async {
  await t.enterText(find.byType(TextField).last, reason);
  await t.tap(find.descendant(
      of: find.byType(AlertDialog).last, matching: find.text(action)));
  await _settle(t);
}

/// Every paragraph showing exactly [text].
Iterable<RenderParagraph> _paragraphs(String text) => find
    .text(text)
    .evaluate()
    .map((e) => e.findRenderObject())
    .whereType<RenderParagraph>();

bool _cut(String text) {
  final ps = _paragraphs(text).toList();
  expect(ps, isNotEmpty, reason: '"$text" is on screen');
  return ps.any((p) => p.didExceedMaxLines);
}

/// Whether the copy of [text] inside the stay dialog was cut short; the
/// board behind it may show the same words in a cell that is allowed to
/// end in `…` (a guest's name, with its tooltip).
bool _cutInDialog(String text) {
  final ps = _inDialog(find.text(text))
      .evaluate()
      .map((e) => e.findRenderObject())
      .whereType<RenderParagraph>()
      .toList();
  expect(ps, isNotEmpty, reason: '"$text" is in the dialog');
  return ps.any((p) => p.didExceedMaxLines);
}

/// Nothing inside the dialogs is cut.
void _expectNothingCutInDialogs(WidgetTester t, String where) {
  final cut = <String>[
    for (final e in find
        .descendant(of: find.byType(Dialog), matching: find.byType(RichText))
        .evaluate())
      if (e.findRenderObject() case final RenderParagraph p
          when p.didExceedMaxLines)
        p.text.toPlainText(),
  ];
  expect(cut, isEmpty, reason: 'cut at $where');
}

const _allPresses = [
  'Mark checked in',
  'Mark checked out',
  'Mark no-show',
  'Cancel stay',
  'Mark left early',
  'Undo check-in',
  'Undo check-out',
  'Undo no-show',
  'Undo left early',
  'Undo cancel',
  'Add a note',
];

void _expectPresses(List<String> offered, String why) {
  for (final p in _allPresses) {
    expect(_inDialog(find.text(p)),
        offered.contains(p) ? findsOneWidget : findsNothing,
        reason: '$p on $why');
  }
  expect(_inDialog(find.text('Open booking')), findsOneWidget, reason: why);
  expect(_inDialog(find.text('Close')), findsOneWidget, reason: why);
}

// The sample day's stays, by key.
const _imtiaz = 'MF-BKG-261130-123480#c1'; // not marked, due yesterday
const _hira = 'MF-BKG-261201-123481#c1'; // arriving, no confirmation no.
const _bilal = 'MF-BKG-261207-123487#c1'; // checked in today, out 11 Dec
const _kamran = 'MF-BKG-261209-123489#c1'; // in house, 5 to 10 Dec
const _uzma = 'MF-BKG-261210-123490#c1'; // in house, 6 to 9 Dec
const _javed = 'MF-BKG-261212-123492#c1'; // checked out today
const _shazia = 'MF-BKG-261214-123494#c1'; // leaving today, never in
const _tahir = 'MF-BKG-261215-123495#c1'; // no-show
const _sanaUllah = kBoardCancelledStay; // cancelled from the board

// ── More stays for the steps the sample day lacks ───────────────────

String _iso(DateTime t) => t.toUtc().toIso8601String();

BookingComponent _line({
  required String checkIn,
  String checkOut = '',
  ComponentStatus status = ComponentStatus.confirmed,
  String hotel = 'Elaf Kinda',
  String ref = 'ELK-90055',
}) =>
    BookingComponent(
      id: 'c1',
      kind: 'hotel',
      status: status,
      supplierName: hotel,
      supplierRef: ref,
      startAt: OpsDay.tryParse(checkIn)!.startUtc(5),
      endAt: OpsDay.tryParse(checkOut)?.startUtc(5),
      fields: {
        'hotelName': hotel,
        'city': 'Makkah',
        'roomType': 'Double',
        'rooms': 1,
        'adults': 2,
        'mealPlan': 'Breakfast',
      },
    );

ConfirmedBooking _booking(
  String number,
  String customer,
  BookingComponent line, {
  BookingStage stage = BookingStage.confirmed,
  Map<String, dynamic> ops = const {},
  DateTime? updatedAt,
  BookingCancellation cancellation = const BookingCancellation(),
}) =>
    ConfirmedBooking(
      number: number,
      stage: stage,
      customerName: customer,
      phone: '+92 300 0000000',
      dept: 'hotels',
      components: [line],
      ops: ops,
      cancellation: cancellation,
      createdBy: 'omar.farooq@example.test',
      createdAt: DateTime.utc(2026, 12, 1, 9),
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 7, 9),
    ).rollUp(now: DateTime.utc(2026, 12, 7, 9));

Map<String, dynamic> _entry(String action, String from, String to,
        DateTime at, [Map<String, String> extra = const {}]) =>
    {
      'action': action,
      'from': from,
      'to': to,
      'at': _iso(at),
      'by': 'sana.khalid@example.test',
      'byName': 'Sana Khalid',
      ...extra,
    };

const _future = 'MF-BKG-261209-123600#c1';
const _leftEarly = 'MF-BKG-261205-123601#c1';
const _declined = 'MF-BKG-261208-123602#c1';
const _formCancel = 'MF-BKG-261208-123603#c1';
const _staleCancel = 'MF-BKG-261208-123604#c1';
const _bookingCancelled = 'MF-BKG-261208-123605#c1';
const _requestedIn = 'MF-BKG-261208-123606#c1';
const _rescheduled = 'MF-BKG-261208-123607#c1';
const _zainab = 'MF-BKG-261225-123651#c1';

/// Wednesday 6 January 2027, 14:10 Lahore.
final _laterNow = DateTime.utc(2027, 1, 6, 9, 10);

/// Seen at [_laterNow]: a stay checked in on 25 Dec and never marked as
/// leaving on 30 Dec, on a completed booking, waitlisted with the hotel:
/// the longest flag (`Not marked: was due to leave on Wed 30 Dec`) beside
/// both pills, and a stamp with its day (`by Sana K. · 25 Dec, 15:00`).
ConfirmedBooking _longestStay() => _booking(
      'MF-BKG-261225-123651',
      'Zainab Fatima Siddiqui',
      _line(
          checkIn: '2026-12-25',
          checkOut: '2026-12-30',
          status: ComponentStatus.waitlisted,
          hotel: 'Dar Al Iman InterContinental',
          ref: 'DAI-30501'),
      stage: BookingStage.completed,
      ops: {
        'c1': {
          'status': 'checkedIn',
          'day': '2026-12-25',
          'checkedInAt': _iso(DateTime.utc(2026, 12, 25, 10)),
          'history': [
            _entry('checkIn', 'reserved', 'checkedIn',
                DateTime.utc(2026, 12, 25, 10)),
          ],
        },
      },
    );

/// One stay of each step the sample day does not hold, all on lists of
/// 8 Dec except the future one (9 Dec).
List<ConfirmedBooking> _more() {
  final cancelAt = DateTime.utc(2026, 12, 8, 5);
  return [
    _booking('MF-BKG-261209-123600', 'Waleed Anwar',
        _line(checkIn: '2026-12-09', checkOut: '2026-12-12')),
    _booking(
      'MF-BKG-261205-123601',
      'Saba Karim',
      _line(checkIn: '2026-12-05', checkOut: '2026-12-12'),
      ops: {
        'c1': {
          'status': 'leftEarly',
          'day': '2026-12-05',
          'leftOn': '2026-12-07',
          'reason': 'Family emergency at home.',
          'checkedInAt': _iso(DateTime.utc(2026, 12, 5, 9)),
          'history': [
            _entry('checkIn', 'confirmed', 'checkedIn',
                DateTime.utc(2026, 12, 5, 9)),
            _entry('leftEarly', 'checkedIn', 'leftEarly',
                DateTime.utc(2026, 12, 7, 12), {
              'reason': 'Family emergency at home.',
              'leftOn': '2026-12-07',
            }),
          ],
        },
      },
    ),
    _booking('MF-BKG-261208-123602', 'Danish Iqbal',
        _line(
            checkIn: '2026-12-08',
            checkOut: '2026-12-10',
            status: ComponentStatus.declined)),
    _booking('MF-BKG-261208-123603', 'Erum Naz',
        _line(
            checkIn: '2026-12-08',
            checkOut: '2026-12-10',
            status: ComponentStatus.cancelled)),
    _booking(
      'MF-BKG-261208-123604',
      'Faisal Haq',
      _line(
          checkIn: '2026-12-08',
          checkOut: '2026-12-10',
          status: ComponentStatus.cancelled),
      // Saved after the board's cancel: the cancel is stale (data C2).
      updatedAt: cancelAt.add(const Duration(minutes: 20)),
      ops: {
        'c1': {
          'reason': 'Guest changed plans.',
          'day': '2026-12-08',
          'history': [
            _entry('cancel', 'confirmed', 'cancelled', cancelAt, {
              'reason': 'Guest changed plans.',
              'prevLineStatus': 'confirmed',
            }),
          ],
        },
      },
    ),
    _booking(
      'MF-BKG-261208-123605',
      'Ghazala Riaz',
      _line(checkIn: '2026-12-08', checkOut: '2026-12-10'),
      stage: BookingStage.cancelled,
      cancellation: BookingCancellation(
          at: DateTime.utc(2026, 12, 7, 8),
          by: 'omar.farooq@example.test',
          reason: 'Customer cancelled the whole trip.'),
    ),
    _booking(
      'MF-BKG-261208-123606',
      'Junaid Akram',
      _line(
          checkIn: '2026-12-08',
          checkOut: '2026-12-11',
          status: ComponentStatus.requested),
      ops: {
        'c1': {
          'status': 'checkedIn',
          'day': '2026-12-08',
          'checkedInAt': _iso(DateTime.utc(2026, 12, 8, 6)),
          'history': [
            _entry('checkIn', 'reserved', 'checkedIn',
                DateTime.utc(2026, 12, 8, 6)),
          ],
        },
      },
    ),
    _booking(
      'MF-BKG-261208-123607',
      'Laila Hassan',
      _line(checkIn: '2026-12-08', checkOut: '2026-12-11'),
      // Checked in for 7 Dec; the check-in date was moved to 8 Dec on
      // the booking afterwards (C14).
      ops: {
        'c1': {
          'status': 'checkedIn',
          'day': '2026-12-07',
          'checkedInAt': _iso(DateTime.utc(2026, 12, 7, 10)),
          'history': [
            _entry('checkIn', 'confirmed', 'checkedIn',
                DateTime.utc(2026, 12, 7, 10)),
          ],
        },
      },
    ),
  ];
}

void main() {
  testWidgets('the type under test is the real Inter', (t) async {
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

  // ── Every width, by day and at night ─────────────────────────────

  for (final dark in [false, true]) {
    group(dark ? 'at night' : 'by day', () {
      for (final w in _widths) {
        testWidgets('W $w: the stay dialog, the early check-out question '
            'and the left-early dialog, nothing cut', (t) async {
          await _pump(t, w: w, dark: dark);
          await _open(t, _imtiaz);
          expect(t.takeException(), isNull);
          for (final s in [
            'CONFIRMED',
            'Not marked: was due yesterday',
            'Imtiaz Rana',
            '3 guests · MF-BKG-261130-123480',
            'Mark checked in',
            'Mark no-show',
            'Cancel stay',
            'Add a note',
            'Open booking',
            'Close',
            'No changes yet.',
          ]) {
            expect(_cut(s), isFalse, reason: '"$s" at W $w');
          }
          // The detail rows wrap; they are never cut.
          for (final s in ['Mon 7 Dec 2026', 'MF-BKG-261130-123480 · Confirmed']) {
            expect(_inDialog(find.text(s)), findsOneWidget, reason: s);
          }
          _expectNothingCutInDialogs(t, 'stay dialog, W $w');
          await _close(t);

          await _open(t, _bilal);
          for (final s in [
            'CHECKED IN',
            'by Sana K. · 13:40',
            'Mark checked out',
            'Mark left early',
            'Undo check-in',
          ]) {
            expect(_cut(s), isFalse, reason: '"$s" at W $w');
          }
          await _press(t, 'Mark checked out');
          expect(find.text('Check out before the booked date?'),
              findsOneWidget);
          _expectNothingCutInDialogs(t, 'early check-out, W $w');
          await t.tap(find.descendant(
              of: find.byType(AlertDialog).last,
              matching: find.text('Mark left early')));
          await _settle(t);
          expect(find.text('Mark left early?'), findsOneWidget);
          expect(_cut('Tue 8 Dec 2026'), isFalse);
          _expectNothingCutInDialogs(t, 'left early, W $w');
          expect(t.takeException(), isNull);
          await t.tap(find.descendant(
              of: find.byType(AlertDialog).last,
              matching: find.text('Go back')));
          await _settle(t);
          await _close(t);
        });

        testWidgets('W $w: the stay dialog with the longest flag, both pills '
            'and a dated stamp, nothing cut', (t) async {
          await _pump(t,
              w: w, dark: dark, now: _laterNow, more: [_longestStay()]);
          await _open(t, _zainab, tab: 'All');
          expect(t.takeException(), isNull);
          for (final s in [
            'CHECKED IN',
            'by Sana K. · 25 Dec, 15:00',
            'Not marked: was due to leave on Wed 30 Dec',
            'SUPPLIER: WAITLISTED',
            'BOOKING COMPLETED',
            'Zainab Fatima Siddiqui',
            '2 guests · MF-BKG-261225-123651',
            'Mark checked out',
            'Mark left early',
            'Undo check-in',
            'Add a note',
            'Open booking',
            'Close',
          ]) {
            expect(_cutInDialog(s), isFalse, reason: '"$s" at W $w');
          }
          expect(_inDialog(find.text('Fri 25 Dec, 15:00 by Sana K.')),
              findsOneWidget);
          _expectNothingCutInDialogs(t, 'longest stay dialog, W $w');
          await _close(t);
        });
      }
    });
  }

  // ── The presses of every step ─────────────────────────────────────

  testWidgets('the stay dialog offers the presses of the step, and Open '
      'booking always', (t) async {
    await _pump(t, more: _more());

    await _open(t, _imtiaz);
    _expectPresses(
        ['Mark checked in', 'Mark no-show', 'Cancel stay', 'Add a note'],
        'Confirmed, due yesterday');
    // Mark checked in is the main button, the others are other actions.
    expect(
        find.ancestor(
            of: _inDialog(find.text('Mark checked in')),
            matching: find.byType(FilledButton)),
        findsOneWidget);
    expect(_inDialog(find.text('OTHER ACTIONS')), findsOneWidget);
    expect(_inDialog(find.text('HISTORY')), findsOneWidget);
    // The red ones.
    for (final red in ['Mark no-show', 'Cancel stay']) {
      final button = t.widget<TextButton>(find.ancestor(
          of: _inDialog(find.text(red)), matching: find.byType(TextButton)));
      expect(button.style!.foregroundColor!.resolve({}), cc.error,
          reason: red);
    }
    await _close(t);

    await _open(t, _hira);
    _expectPresses(
        ['Mark checked in', 'Mark no-show', 'Cancel stay', 'Add a note'],
        'Reserved, today');
    expect(_inDialog(find.text('None yet')), findsOneWidget);
    expect(_inDialog(find.text('No confirmation number')), findsOneWidget);
    await _close(t);

    await _open(t, _bilal);
    _expectPresses(
        ['Mark checked out', 'Mark left early', 'Undo check-in', 'Add a note'],
        'Checked in');
    await _close(t);

    await _open(t, _sanaUllah);
    _expectPresses(['Undo cancel', 'Add a note'], 'a board cancel');
    expect(_inDialog(find.text('Customer changed hotel.')), findsWidgets);
    await _close(t);

    await _open(t, _declined);
    _expectPresses(['Add a note'], 'Declined');
    expect(
        _inDialog(find.text(
            'The supplier declined this service. Change it on the booking.')),
        findsOneWidget);
    await _close(t);

    await _open(t, _formCancel);
    _expectPresses(['Add a note'], 'a form cancel');
    expect(_inDialog(find.text('Cancelled on the booking. Change it there.')),
        findsOneWidget);
    await _close(t);

    await _open(t, _staleCancel);
    _expectPresses(['Add a note'], 'a stale board cancel');
    expect(
        _inDialog(find.text('The booking was changed after this cancel, so '
            'the board cannot undo it safely. Change it on the booking.')),
        findsOneWidget);
    await _close(t);

    await _open(t, _bookingCancelled);
    _expectPresses(['Add a note'], 'a cancelled booking');
    expect(_inDialog(find.text('BOOKING CANCELLED')), findsOneWidget);
    expect(_inDialog(find.text('Customer cancelled the whole trip.')),
        findsOneWidget);
    expect(_inDialog(find.textContaining('Change it')), findsNothing);
    await _close(t);

    await _open(t, _javed, tab: 'Departures');
    _expectPresses(['Undo check-out', 'Add a note'], 'Checked out');
    await _close(t);

    await _open(t, _tahir, tab: 'All');
    _expectPresses(['Undo no-show', 'Add a note'], 'No-show');
    expect(_inDialog(find.text('Guest did not arrive.')), findsWidgets);
    await _close(t);

    await _open(t, _leftEarly, tab: 'All');
    _expectPresses(['Undo left early', 'Add a note'], 'Left early');
    expect(_inDialog(find.text('Mon 7 Dec 2026')), findsOneWidget,
        reason: 'Left on');
    expect(_inDialog(find.text('Family emergency at home.')), findsWidgets);
    expect(_inDialog(find.text('Sat 5 Dec, 14:00 by Sana K.')), findsOneWidget);
    await _close(t);

    // A future check-in: no check-in or no-show before the day.
    await _tapTab(t, 'Arrivals');
    // The day chips sit beside the tabs: scrolled off the top as well.
    await t.ensureVisible(find.text('Tomorrow'));
    await t.pump();
    await t.tap(find.text('Tomorrow'));
    await _settle(t);
    await _open(t, _future);
    _expectPresses(['Cancel stay', 'Add a note'], 'a future check-in');
    await _close(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('a view-only login reads the stay, and has no press',
      (t) async {
    await _pump(t, me: opsViewer);
    await _open(t, _imtiaz);
    _expectPresses(const [], 'view only');
    expect(_inDialog(find.text('OTHER ACTIONS')), findsNothing);
    expect(_inDialog(find.text('HISTORY')), findsOneWidget);
  });

  testWidgets('L15: a view-only login reads where to change a closed stay '
      'with no Undo', (t) async {
    // The Hotels desk sees every stay; this login has no update right.
    const viewer = StaffMember(
      email: 'hotels.viewer@example.test',
      name: 'Hina Tariq',
      department: Department.hotels,
      perms: {'bookings.view': true},
      permsConfigured: true,
    );
    await _pump(t, me: viewer, more: _more());
    await _open(t, _declined);
    _expectPresses(const [], 'view only, Declined');
    expect(
        _inDialog(find.text(
            'The supplier declined this service. Change it on the booking.')),
        findsOneWidget);
    await _close(t);
    await _open(t, _formCancel);
    expect(_inDialog(find.text('Cancelled on the booking. Change it there.')),
        findsOneWidget);
    await _close(t);
    await _open(t, _sanaUllah);
    expect(_inDialog(find.textContaining('Change it')), findsNothing,
        reason: 'an editor has Undo here, so no sentence');
    await _close(t);
  });

  for (final (label, now) in [
    ('14:10', kHotelNow),
    // Before 03:00 the not-marked flag is still grey (data C9); the
    // check-in date is late all the same (1.9).
    ('02:30', DateTime.utc(2026, 12, 7, 21, 30)),
  ]) {
    testWidgets('at $label PKT the check-in date of a stay nobody marked is '
        'amber, 600 (1.9, 5.7.1)', (t) async {
      await _pump(t, now: now);
      await _open(t, _imtiaz);
      OpsDetailRow row() => t.widget<OpsDetailRow>(find.byWidgetPredicate(
          (w) => w is OpsDetailRow && w.label == 'Check-in'));
      expect(row().value, 'Mon 7 Dec 2026');
      expect(row().valueStyle!.color, cc.warning);
      expect(row().valueStyle!.fontWeight, FontWeight.w600);
      final value = t.widget<SelectableText>(find.descendant(
          of: find.byWidgetPredicate(
              (w) => w is OpsDetailRow && w.label == 'Check-in'),
          matching: find.byType(SelectableText)));
      expect(value.style!.color, cc.warning);
      await _close(t);

      await _open(t, _hira);
      expect(row().value, 'Tue 8 Dec 2026');
      expect(row().valueStyle, isNull);
    });
  }

  // ── Departures: checked in and out from the dialog (S13) ──────────

  testWidgets('a stay nobody checked in, on Departures, is checked in and '
      'then out from its dialog, which follows each press', (t) async {
    final fake = await _pump(t);
    await _tapTab(t, 'Departures');
    expect(
        find.descendant(
            of: find.byKey(const ValueKey(_shazia)),
            matching: find.byWidgetPredicate(
                (w) => w is FilledButton || w is OutlinedButton)),
        findsNothing);
    await _open(t, _shazia, tab: 'Departures');
    _expectPresses(
        ['Mark checked in', 'Mark no-show', 'Cancel stay', 'Add a note'],
        'Confirmed, leaving today');

    await _press(t, 'Mark checked in');
    expect(fake.commands.last.action, OpsAction.stayCheckIn);
    expect(fake.commands.last.number, 'MF-BKG-261214-123494');
    expect(find.text('Checked in · 14:10'), findsOneWidget);
    // Snackbars queue: clear this one so the next shows at once.
    ScaffoldMessenger.of(t.element(find.byType(HotelCheckinsSection)))
        .removeCurrentSnackBar();
    await _settle(t);
    expect(_inDialog(find.text('CHECKED IN')), findsOneWidget);
    expect(_inDialog(find.text('Tue 8 Dec, 14:10 by Test U.')), findsOneWidget);
    expect(_inDialog(find.text('14:10 · Marked checked in · Test U.')),
        findsOneWidget);
    _expectPresses(
        ['Mark checked out', 'Mark left early', 'Undo check-in', 'Add a note'],
        'just checked in');

    // Its check-out day is today: no question.
    await _press(t, 'Mark checked out');
    expect(find.text('Check out before the booked date?'), findsNothing);
    expect(fake.commands.last.action, OpsAction.stayCheckOut);
    expect(find.text('Checked out · 14:10'), findsOneWidget);
    expect(_inDialog(find.text('CHECKED OUT')), findsOneWidget);
    expect(_inDialog(find.text('Tue 8 Dec, 14:10 by Test U.')), findsNWidgets(2));
    _expectPresses(['Undo check-out', 'Add a note'], 'checked out');
    final raw = fake.rawDoc('MF-BKG-261214-123494');
    expect((raw['ops'] as Map)['c1']['status'], 'checkedOut');
    expect(t.takeException(), isNull);
  });

  // ── The early check-out question ──────────────────────────────────

  testWidgets('Mark checked out before the booked day asks first, and '
      'each answer does what it says', (t) async {
    final fake = await _pump(t);
    await _open(t, _bilal);
    await _press(t, 'Mark checked out');
    expect(find.text('Check out before the booked date?'), findsOneWidget);
    expect(
        find.text('The booking says check-out on Fri 11 Dec. If the guest '
            'left early, choose Mark left early so the real leaving date and '
            'the reason are kept.'),
        findsOneWidget);
    final question = find.byType(AlertDialog).last;
    for (final b in ['Go back', 'Mark left early', 'Mark checked out']) {
      expect(find.descendant(of: question, matching: find.text(b)),
          findsOneWidget);
    }
    expect(
        find.ancestor(
            of: find.descendant(
                of: question, matching: find.text('Mark checked out')),
            matching: find.byType(FilledButton)),
        findsOneWidget);
    expect(
        find.ancestor(
            of: find.descendant(
                of: question, matching: find.text('Mark left early')),
            matching: find.byType(OutlinedButton)),
        findsOneWidget);

    // Go back: nothing is written.
    await t.tap(find.descendant(of: question, matching: find.text('Go back')));
    await _settle(t);
    expect(find.text('Check out before the booked date?'), findsNothing);
    expect(fake.commands, isEmpty);

    // Mark checked out: written.
    await _press(t, 'Mark checked out');
    await t.tap(find.descendant(
        of: find.byType(AlertDialog).last,
        matching: find.text('Mark checked out')));
    await _settle(t);
    expect(fake.commands.single.action, OpsAction.stayCheckOut);
    expect(find.text('Checked out · 14:10'), findsOneWidget);
    await _close(t);

    // From a row: the same question, and Mark left early opens the
    // left-early dialog.
    await _tapTab(t, 'In house');
    final kamranButton = find.descendant(
        of: find.byKey(const ValueKey(_kamran)),
        matching: find.text('Mark checked out'));
    await t.tap(kamranButton);
    await _settle(t);
    expect(find.text('Check out before the booked date?'), findsOneWidget);
    await t.tap(find.descendant(
        of: find.byType(AlertDialog).last,
        matching: find.text('Mark left early')));
    await _settle(t);
    expect(find.text('Mark left early?'), findsOneWidget);
    expect(fake.commands.length, 1);
    expect(t.takeException(), isNull);
  });

  // ── Left early ────────────────────────────────────────────────────

  testWidgets('left early: the day from check-in to the earlier of today '
      'and the day before check-out, a reason, and what it writes',
      (t) async {
    final fake = await _pump(t);
    await _open(t, _kamran, tab: 'In house');
    await _press(t, 'Mark left early');
    expect(find.text('Mark left early?'), findsOneWidget);
    expect(
        find.text('Record the day the guest really left and why. It is '
            'needed if a refund is discussed.'),
        findsOneWidget);
    expect(find.text('Left on'), findsOneWidget);
    // Kamran Shah: 5 Dec to 10 Dec, today 8 Dec: the last day is today.
    expect(find.text('Tue 8 Dec 2026'), findsOneWidget);
    await t.tap(find.text('Tue 8 Dec 2026'));
    await _settle(t);
    final picker = t.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.firstDate, DateTime(2026, 12, 5));
    expect(picker.lastDate, DateTime(2026, 12, 8));
    expect(picker.initialDate, DateTime(2026, 12, 8));
    await t.tap(find.descendant(
        of: find.byType(DatePickerDialog), matching: find.text('6')));
    await t.tap(find.text('OK'));
    await _settle(t);
    expect(find.text('Sun 6 Dec 2026'), findsOneWidget);

    // No reason: refused in the dialog's own words.
    final left = find.byType(AlertDialog).last;
    await t.tap(
        find.descendant(of: left, matching: find.text('Mark left early')));
    await _settle(t);
    expect(find.text('Write a short reason first.'), findsOneWidget);
    expect(fake.commands, isEmpty);

    await t.enterText(find.byType(TextField).last, 'Flight moved earlier');
    await t.tap(
        find.descendant(of: left, matching: find.text('Mark left early')));
    await _settle(t);
    final cmd = fake.commands.single;
    expect(cmd.action, OpsAction.stayLeftEarly);
    expect(cmd.leftOn, const OpsDay(2026, 12, 6));
    expect(cmd.reason, 'Flight moved earlier');
    expect(find.text('Marked left early'), findsOneWidget);
    expect(_inDialog(find.text('LEFT EARLY')), findsOneWidget);
    expect(_inDialog(find.text('Sun 6 Dec 2026')), findsOneWidget);
    expect(_inDialog(find.text('Flight moved earlier')), findsWidgets);
    expect(
        _inDialog(
            find.text('14:10 · Marked left early (left on 6 Dec) · Test U.')),
        findsOneWidget);
    _expectPresses(['Undo left early', 'Add a note'], 'left early');
    await _close(t);

    // Uzma Khan: 6 Dec to 9 Dec: the day before check-out is today.
    await _open(t, _uzma, tab: 'In house');
    await _press(t, 'Mark left early');
    await t.tap(find.text('Tue 8 Dec 2026'));
    await _settle(t);
    final second = t.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(second.firstDate, DateTime(2026, 12, 6));
    expect(second.lastDate, DateTime(2026, 12, 8));
    expect(t.takeException(), isNull);
  });

  testWidgets('left early before the booked check-out, from a stay due to '
      'leave after today: the last day is today', (t) async {
    await _pump(t);
    await _open(t, _bilal);
    await _press(t, 'Mark left early');
    // Bilal Qureshi: 8 Dec to 11 Dec: today is both the first and the
    // last day.
    await t.tap(find.descendant(
        of: find.byType(AlertDialog).last,
        matching: find.text('Tue 8 Dec 2026')));
    await _settle(t);
    final picker = t.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.firstDate, DateTime(2026, 12, 8));
    expect(picker.lastDate, DateTime(2026, 12, 8));
  });

  // ── Every undo, the cancel and the no-show ────────────────────────

  for (final (key, tab, press, title, message, success, action, after) in [
    (
      _bilal,
      'Arrivals',
      'Undo check-in',
      'Undo the check-in?',
      'The stay goes back to Confirmed.',
      'Check-in undone',
      OpsAction.stayUndo,
      'CONFIRMED',
    ),
    (
      _requestedIn,
      'Arrivals',
      'Undo check-in',
      'Undo the check-in?',
      'The stay goes back to Reserved.',
      'Check-in undone',
      OpsAction.stayUndo,
      'RESERVED',
    ),
    (
      _javed,
      'Departures',
      'Undo check-out',
      'Undo the check-out?',
      'The stay goes back to Checked in.',
      'Check-out undone',
      OpsAction.stayUndo,
      'CHECKED IN',
    ),
    (
      _tahir,
      'All',
      'Undo no-show',
      'Undo the no-show?',
      'The stay goes back to Confirmed.',
      'No-show undone',
      OpsAction.stayUndo,
      'CONFIRMED',
    ),
    (
      _leftEarly,
      'All',
      'Undo left early',
      'Undo left early?',
      'The stay goes back to Checked in.',
      'Left early undone',
      OpsAction.stayUndo,
      'CHECKED IN',
    ),
    (
      _sanaUllah,
      'Arrivals',
      'Undo cancel',
      'Undo the cancel?',
      'The line goes back to Confirmed with the hotel.',
      'Cancel undone',
      OpsAction.undoCancel,
      'CONFIRMED',
    ),
    (
      _hira,
      'Arrivals',
      'Cancel stay',
      'Cancel this stay?',
      'The hotel line on booking MF-BKG-261201-123481 is marked Cancelled.',
      'Stay cancelled',
      OpsAction.cancelLine,
      'CANCELLED',
    ),
    (
      _imtiaz,
      'Arrivals',
      'Mark no-show',
      'Mark this stay as no-show?',
      'Use this when the guest did not arrive.',
      'Marked no-show',
      OpsAction.stayNoShow,
      'NO-SHOW',
    ),
  ]) {
    testWidgets('$press: "$title" with its reason, then "$success"',
        (t) async {
      final fake = await _pump(t, more: _more());
      await _open(t, key, tab: tab);
      await _press(t, press);
      expect(find.text(title), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Reason (one short line)'), findsOneWidget);
      final destructive =
          press == 'Cancel stay' || press == 'Mark no-show';
      final confirm = find.ancestor(
          of: find.descendant(
              of: find.byType(AlertDialog).last, matching: find.text(press)),
          matching: find.byType(FilledButton));
      expect(confirm, findsOneWidget);
      final fill = t.widget<FilledButton>(confirm).style?.backgroundColor
          ?.resolve({});
      if (destructive) {
        expect(fill, cc.error);
      } else {
        expect(fill, isNull);
      }
      await _giveReason(t, press, reason: 'Desk confirmed it');
      final cmd = fake.commands.single;
      expect(cmd.action, action);
      expect(cmd.reason, 'Desk confirmed it');
      expect(cmd.number, key.split('#').first);
      expect(find.text(success), findsOneWidget);
      // The dialog stays open and follows the press.
      expect(_inDialog(find.text(after)), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a board cancel can be undone at once: Cancel stay offers '
      'Undo cancel', (t) async {
    final fake = await _pump(t);
    await _open(t, _hira);
    await _press(t, 'Cancel stay');
    await _giveReason(t, 'Cancel stay', reason: 'Guest asked to cancel');
    expect(_inDialog(find.text('CANCELLED')), findsOneWidget);
    _expectPresses(['Undo cancel', 'Add a note'], 'just cancelled');
    // A line press: the line itself, and updatedAt the press moment.
    final raw = fake.rawDoc('MF-BKG-261201-123481');
    expect(raw['updatedAt'], kHotelNow.toIso8601String());
    expect(((raw['components'] as List).single as Map)['status'], 'cancelled');
    expect(((raw['ops'] as Map)['c1'] as Map)['reason'],
        'Guest asked to cancel');
    expect(fake.commands.single.action, OpsAction.cancelLine);
  });

  // ── Notes, history, moments ───────────────────────────────────────

  testWidgets('notes: the latest as a block, the earlier ones as small '
      'lines', (t) async {
    final fake = await _pump(t);
    await _open(t, _imtiaz);
    await _press(t, 'Add a note');
    expect(find.text('Headline *'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'Late arrival');
    await t.enterText(find.byType(TextField).at(1), 'Lands after midnight.');
    await t.tap(find.text('Add note'));
    await _settle(t);
    expect(fake.commands.single.action, OpsAction.addNote);
    expect(fake.commands.single.noteHeadline, 'Late arrival');
    expect(fake.commands.single.noteText, 'Lands after midnight.');
    expect(find.text('Note added'), findsOneWidget);
    expect(_inDialog(find.byType(OpsNoteBlock)), findsOneWidget);
    expect(_inDialog(find.text('Late arrival')), findsOneWidget);
    expect(_inDialog(find.text('Note by Test U. · 14:10')), findsOneWidget);
    expect(_inDialog(find.text('Earlier notes')), findsNothing);
    // A note changes no step.
    expect(_inDialog(find.text('CONFIRMED')), findsOneWidget);

    await _press(t, 'Add a note');
    await t.enterText(find.byType(TextField).at(0), 'Called the hotel');
    await t.tap(find.text('Add note'));
    await _settle(t);
    expect(_inDialog(find.text('Earlier notes')), findsOneWidget);
    expect(
        _inDialog(find.text(
            '14:10 · Late arrival — Lands after midnight. · Test U.')),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the history, newest first, and the marked moments only for '
      'the steps that have them (Y28)', (t) async {
    await _pump(t, more: _more());
    await _open(t, _javed, tab: 'Departures');
    expect(_inDialog(find.text('Thu 3 Dec, 14:00 by Sana K.')), findsOneWidget);
    expect(_inDialog(find.text('Tue 8 Dec, 11:00 by Sana K.')), findsOneWidget);
    final newer = t.getRect(
        _inDialog(find.text('11:00 · Marked checked out · Sana K.')));
    final older = t.getRect(
        _inDialog(find.text('3 Dec, 14:00 · Marked checked in · Sana K.')));
    expect(newer.top, lessThan(older.top));
    expect(_inDialog(find.text('by Sana K. · 11:00')), findsOneWidget);
    await _close(t);

    // Rescheduled: the stored step is ignored, and so are its moments.
    await _open(t, _rescheduled);
    expect(_inDialog(find.text('CONFIRMED')), findsOneWidget);
    expect(_inDialog(find.text('Rescheduled since marked checked in on 7 Dec')),
        findsOneWidget);
    expect(
        _inDialog(find.text('Marked checked in on 7 Dec before the check-in '
            'date was moved to 8 Dec on the booking. The board starts it '
            'again from Confirmed.')),
        findsOneWidget);
    expect(
        find.byWidgetPredicate(
            (w) => w is OpsDetailRow && w.label == 'Checked in'),
        findsNothing);
    expect(_inDialog(find.textContaining('Mon 7 Dec, 15:00')), findsNothing);
    _expectPresses(
        ['Mark checked in', 'Mark no-show', 'Cancel stay', 'Add a note'],
        'rescheduled');
  });

  testWidgets('a stay no longer on the board', (t) async {
    await _pump(t);
    unawaited(showStayDialog(
        t.element(find.byType(HotelCheckinsSection)), 'MF-BKG-261201-999999#c1'));
    await _settle(t);
    expect(_inDialog(find.text('Stay')), findsOneWidget);
    expect(find.text('This stay is no longer on the board.'), findsOneWidget);
    await t.tap(find.text('Close'));
    await _settle(t);
    expect(find.byType(StayDialog), findsNothing);
  });

  testWidgets('a refused press says so in plain words, and the dialog stays',
      (t) async {
    final fake = await _pump(t);
    await _open(t, _imtiaz);
    fake.failNext = const OpsConflict('This stay changed while you were '
        'looking. It is now Checked in — Omar F. · 14:05. Nothing was saved.');
    await _press(t, 'Mark checked in');
    expect(
        find.text('This stay changed while you were looking. It is now '
            'Checked in — Omar F. · 14:05. Nothing was saved.'),
        findsOneWidget);
    expect(find.byType(StayDialog), findsOneWidget);
    expect(_inDialog(find.text('CONFIRMED')), findsOneWidget);
  });

  testWidgets("the main button reads Saving… while its press is written",
      (t) async {
    final gate = Completer<void>();
    final fake =
        await _pump(t, writer: (fake) => _SlowWriter(gate.future, fake));
    await _open(t, _imtiaz);
    await t.tap(_inDialog(find.text('Mark checked in')));
    await t.pump();
    expect(_inDialog(find.text('Saving…')), findsOneWidget);
    final button = t.widget<FilledButton>(find.ancestor(
        of: _inDialog(find.text('Saving…')),
        matching: find.byType(FilledButton)));
    expect(button.onPressed, isNull);
    final noShow = t.widget<TextButton>(find.ancestor(
        of: _inDialog(find.text('Mark no-show')),
        matching: find.byType(TextButton)));
    expect(noShow.onPressed, isNull, reason: 'every press waits');
    gate.complete();
    await _settle(t);
    expect(_inDialog(find.text('Saving…')), findsNothing);
    expect(fake.commands.single.action, OpsAction.stayCheckIn);
    expect(_inDialog(find.text('Mark checked out')), findsOneWidget);
  });

  for (final refused in [false, true]) {
    testWidgets(
        'a press ${refused ? 'refused' : 'written'} after its stay dialog '
        'was closed still says so: it runs with the board (Y33)', (t) async {
      const conflict = 'This stay changed while you were looking. It is now '
          'Cancelled — Omar F. · 14:05. Nothing was saved.';
      final gate = Completer<void>();
      final fake =
          await _pump(t, writer: (fake) => _SlowWriter(gate.future, fake));
      if (refused) fake.failNext = const OpsConflict(conflict);
      await _open(t, _imtiaz);
      await t.tap(_inDialog(find.text('Mark checked in')));
      await t.pump();
      expect(_inDialog(find.text('Saving…')), findsOneWidget);
      // Close stays open to the person while the press is written.
      await _close(t);
      gate.complete();
      await _settle(t);
      expect(fake.commands.single.action, OpsAction.stayCheckIn);
      expect(find.text(refused ? conflict : 'Checked in · 14:10'),
          findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  test('the guests in words, and the spoken day', () {
    final stays = allStays(sampleHotelDay(kHotelNow));
    StayView stay(String key) => stays.firstWhere((s) => s.key == key);
    expect(stayGuestsWords(stay(_imtiaz)), '3 guests');
    expect(stayGuestsWords(stay('MF-BKG-261203-123483#c1')), '6 guests');
    expect(staySpokenDay(const OpsDay(2026, 12, 7)), 'Monday 7 December');
    expect(stayLongDay(const OpsDay(2026, 12, 8)), 'Tuesday, 8 December');
    expect(stayDateWithYear(const OpsDay(2026, 12, 30)), 'Wed 30 Dec 2026');
  });

  // ── A stay that comes from an invoice (D17) ──────────────────────

  group('a stay from an invoice', () {
    const seesInvoices = StaffMember(
      email: 'hotels.desk@example.test',
      name: 'Mariam Iqbal',
      department: Department.hotels,
      perms: {
        'bookings.view': true,
        'bookings.update': true,
        'invoices.view': true,
      },
      permsConfigured: true,
    );

    /// The window of the first stay of [b], alone on a page, on Sunday 10
    /// January 2027. Answers what it asked for: the histories and the
    /// invoices.
    Future<({List<String> timeline, List<String> invoice})> window(
      WidgetTester t,
      ConfirmedBooking b, {
      double w = 1144,
      double height = 3000,
      bool dark = false,
      StaffMember me = seesInvoices,
      Future<List<Map<String, dynamic>>> Function()? timeline,
      Future<Map<String, dynamic>?> Function()? invoice,
      String? rangeKey,
      Map<String, List<ConfirmedBooking>>? ranges,
    }) async {
      final asked = (timeline: <String>[], invoice: <String>[]);
      final pane = _pane(w);
      _window(t, pane, height);
      if (dark) _night();
      await t.pumpWidget(ProviderScope(
        retry: (_, _) => null,
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
          confirmedBookingsProvider
              .overrideWith((ref) => Stream.value(const [])),
          opsRangeBookingsProvider.overrideWith((ref, key) => Stream.value(
              OpsRangeResult(
                  ranges == null ? [b] : ranges[key] ?? const []))),
          opsClockProvider.overrideWithValue(() => kInvoiceNow),
          stayReaderProvider.overrideWithValue((
            timeline: (number, lineId) {
              asked.timeline.add('$number#$lineId');
              return timeline == null ? Future.value(const []) : timeline();
            },
            invoice: (doc) {
              asked.invoice.add(doc);
              return invoice == null
                  ? Future.value(const {'status': 'unpaid', 'total': 300000})
                  : invoice();
            },
          )),
        ],
        child: _app(Builder(
          builder: (context) => TextButton(
            onPressed: () => showStayDialog(
                context, '${b.number}#${b.components.first.id}',
                rangeKey: rangeKey),
            child: const Text('Open the stay'),
          ),
        )),
      ));
      await _settle(t);
      await t.tap(find.text('Open the stay'));
      await _settle(t);
      expect(find.byType(StayDialog), findsOneWidget);
      return asked;
    }

    /// The facts on screen, `label: value`, from the top.
    List<String> facts() => [
          for (final e in _inDialog(find.byWidgetPredicate(
              (w) => w is DetailRow || w is OpsDetailRow)).evaluate())
            if (e.widget case DetailRow(:final label, :final value)
                when value.trim().isNotEmpty)
              '$label: $value'
            else if (e.widget case OpsDetailRow(:final label, :final value)
                when value.trim().isNotEmpty)
              '$label: $value',
        ];

    String? fact(String label) => facts()
        .where((f) => f.startsWith('$label: '))
        .map((f) => f.substring(label.length + 2))
        .firstOrNull;

    testWidgets('every fact, in its order', (t) async {
      await window(
        t,
        invoiceBooking('MF-BKG-270104-100033',
            customer: 'Second Sample Travel and Tours',
            names: 'Adeel Sample · ZZ0000001 · Male\nSana Sample, ZZ0000002\n'
                'Omar Sample ZZ0000003',
            country: 'Saudi Arabia',
            checkIn: '2027-01-10',
            checkOut: '2027-01-15',
            supplier: 'Sample Supplier',
            notes: 'Created from invoice MF-INV-270104-100033.\nLate arrival '
                'by bus.',
            fields: {'specialRequests': 'Two rooms side by side.'},
            ops: checkedInOps(
                '2027-01-10', DateTime.utc(2027, 1, 10, 8, 40))),
        invoice: () async => {'status': 'partial', 'total': 300000},
      );
      expect(facts(), [
        'Hotel: Sample Towers, Makkah, Saudi Arabia',
        'Check-in: Sun 10 Jan 2027',
        'Check-out: Fri 15 Jan 2027',
        'Nights: 5',
        'Room: Quad × 2',
        'Guests: 4 adults, 1 child',
        // Names only: a passport number typed beside one is not shown.
        'Guest names: Adeel Sample, Sana Sample, Omar Sample',
        'Meal plan: Breakfast',
        'Confirmation no.: HCN-7781',
        'Supplier: Sample Supplier',
        'Agent: Second Sample Travel and Tours',
        'Contact: +92 300 0000000 · desk.sample@example.test',
        'Booking: MF-BKG-270104-100033 · Confirmed',
        'Invoice: MF-INV-270104-100033',
        'Payment: Part paid',
        'Special requests: Two rooms side by side.',
        // Without the line the server starts them with.
        'Notes: Late arrival by bus.',
        'Checked in: Sun 10 Jan, 13:40 by Sana K.',
      ]);
      expect(find.textContaining('ZZ0000'), findsNothing);
      expect(find.textContaining('300000'), findsNothing);
      expect(find.textContaining('300,000'), findsNothing);
    });

    /// How much of the fact [words] stands on its first line.
    String firstLine(WidgetTester t, String words) {
      final e = t.allRenderObjects
          .whereType<RenderEditable>()
          .singleWhere((r) => r.text!.toPlainText() == words);
      final line = e.getLineAtOffset(const TextPosition(offset: 0));
      return words.substring(line.start, line.end).trim();
    }

    // W 358 and 328: a phone 390 and one 360 px wide.
    for (final w in [358.0, 328.0]) {
      testWidgets('on a phone ${_pane(w).toInt()} wide no number and no day '
          'is broken in two', (t) async {
        await window(
            t,
            invoiceBooking('MF-BKG-270104-100033',
                checkIn: '2027-01-10', checkOut: '2027-01-20'),
            w: w,
            height: 844);
        expect(firstLine(t, 'MF-INV-270104-100033'), 'MF-INV-270104-100033');
        expect(firstLine(t, 'MF-BKG-270104-100033 · Confirmed'),
            startsWith('MF-BKG-270104-100033'));
        expect(firstLine(t, 'Wed 20 Jan 2027'), 'Wed 20 Jan 2027');
        expect(firstLine(t, '4 adults, 1 child'), '4 adults, 1 child');
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a customer\'s stay, and one the desk made that has no invoice '
        'yet', (t) async {
      await window(
          t,
          invoiceBooking('MF-BKG-270103-100022',
              customer: 'Bilal Sample',
              agent: false,
              names: '',
              email: '',
              checkIn: '2027-01-10',
              checkOut: '2027-01-13',
              ref: ''));
      expect(fact('Customer'), 'Bilal Sample');
      expect(fact('Agent'), isNull);
      expect(fact('Contact'), '+92 300 0000000');
      expect(fact('Confirmation no.'), 'None yet');
      expect(fact('Guest names'), isNull);
      expect(fact('Notes'), isNull);
      expect(fact('Payment'), 'Unpaid');

      await t.pumpWidget(const SizedBox.shrink());
      final asked = await window(
          t,
          _booking(
              'MF-BKG-270107-100143',
              'Fahad Sample',
              _line(checkIn: '2027-01-16', checkOut: '2027-01-18')));
      expect(fact('Invoice'), 'No invoice yet');
      expect(fact('Payment'), isNull);
      expect(asked.invoice, isEmpty);
    });

    testWidgets('a hotel booked in the Booking CRM: every fact its form '
        'holds, as the console stores it', (t) async {
      final typed = _booking(
          'MF-BKG-270107-100154',
          'Omar Sample',
          const BookingComponent(
            id: 'c1',
            kind: 'hotel',
            status: ComponentStatus.confirmed,
            supplierName: 'Sample Supplier',
            supplierRef: 'HCN-1541',
          ).copyWith(
            startAt: const OpsDay(2027, 1, 16).startUtc(5),
            endAt: const OpsDay(2027, 1, 17).startUtc(5),
            fields: {
              'hotelName': 'Sample Garden',
              'city': 'Madinah',
              'country': 'Saudi Arabia',
              'roomType': 'Double',
              'rooms': 1,
              'adults': 1,
              'children': 2,
              'mealPlan': 'Half board',
              'specialRequests': 'A cot in the room.',
            },
          ));
      // The guests are the travellers of the booking, each with a
      // passport the board never shows.
      final stored = ConfirmedBooking.fromMap(typed.number, {
        ...typed.toMap(),
        'email': 'omar.sample@example.test',
        'notes': 'Pays on arrival.',
        'pilgrims': [
          {'name': 'Rida Sample', 'passportNumber': 'ZZ0000001'},
          {'name': 'Saad Sample', 'passportNumber': 'ZZ0000002'},
        ],
      });
      final asked = await window(t, stored);
      expect(facts(), [
        'Hotel: Sample Garden, Madinah, Saudi Arabia',
        'Check-in: Sat 16 Jan 2027',
        'Check-out: Sun 17 Jan 2027',
        'Nights: 1',
        'Room: Double × 1',
        'Guests: 1 adult, 2 children',
        'Guest names: Rida Sample, Saad Sample',
        'Meal plan: Half board',
        'Confirmation no.: HCN-1541',
        'Supplier: Sample Supplier',
        'Customer: Omar Sample',
        'Contact: +92 300 0000000 · omar.sample@example.test',
        'Booking: MF-BKG-270107-100154 · Confirmed',
        'Invoice: No invoice yet',
        'Special requests: A cot in the room.',
        'Notes: Pays on arrival.',
      ]);
      expect(find.textContaining('ZZ0000'), findsNothing);
      expect(asked.invoice, isEmpty);
    });

    group('the payment of its invoice', () {
      final stay = invoiceBooking('MF-BKG-270102-100011',
          checkIn: '2027-01-10', checkOut: '2027-01-15');
      for (final (status, words) in [
        ('unpaid', 'Unpaid'),
        ('partial', 'Part paid'),
        ('paid', 'Paid'),
        ('cancelled', 'Invoice cancelled'),
        ('something new', null),
      ]) {
        testWidgets('$status: ${words ?? 'no row'}', (t) async {
          final asked = await window(t, stay,
              invoice: () async => {'status': status});
          expect(fact('Payment'), words);
          expect(asked.invoice, ['doc-MF-INV-270102-100011']);
        });
      }

      testWidgets('a login that may not see invoices: no row, and nothing is '
          'asked', (t) async {
        final asked = await window(t, stay, me: hotelsDesk);
        expect(fact('Payment'), isNull);
        expect(fact('Invoice'), 'MF-INV-270102-100011');
        expect(asked.invoice, isEmpty);
      });

      testWidgets('it could not be read: the row says so and the stay is '
          'whole', (t) async {
        await window(t, stay,
            invoice: () => Future.error(StateError('offline')));
        expect(fact('Payment'), 'Could not be loaded');
        expect(fact('Hotel'), 'Sample Towers, Makkah');
      });

      for (final gone in ['removed', 'moved']) {
        testWidgets('the invoice no longer has the stay ($gone): what was '
            'paid there is not for it', (t) async {
          final asked = await window(
              t,
              invoiceBooking('MF-BKG-270104-100044',
                  checkIn: '2027-01-06',
                  checkOut: '2027-01-12',
                  kept: {'gone': gone, 'kept': 'desk'}));
          expect(fact('Payment'), isNull);
          expect(asked.invoice, isEmpty);
        });
      }
    });

    group('why it stands, or not', () {
      ConfirmedBooking stay(Map<String, dynamic> kept,
              {ComponentStatus status = ComponentStatus.confirmed}) =>
          invoiceBooking('MF-BKG-270104-100044',
              checkIn: '2027-01-12',
              checkOut: '2027-01-16',
              status: status,
              kept: kept);
      const desk = 'Staff made this stay or have worked on it, so it was not '
          'changed by itself. Cancel or correct it on the booking.';
      const bill = 'A supplier\'s bill for this stay still stands, so it was '
          'not cancelled by itself. Cancel it on the booking when the '
          'supplier has agreed.';
      const gone = 'Cancelled by itself, because the invoice no longer has '
          'this stay. If the invoice gets it back, the stay comes back too.';
      const twin = 'Cancelled by itself, because it was a second record of '
          'the same stay.';
      const moved = 'Cancelled by itself, because this sale is now on '
          'another booking. Work on that booking.';
      for (final (name, booking, flag, sentence) in [
        (
          'taken off, the desk worked on it',
          stay({'gone': 'removed', 'kept': 'desk'}),
          'Taken off invoice MF-INV-270104-100044',
          desk
        ),
        (
          'the invoice says something else',
          stay({
            'kept': 'desk',
            'says': {'checkOut': '2027-01-17'},
          }),
          'Invoice MF-INV-270104-100044 now says: check-out 17 Jan 2027',
          desk
        ),
        (
          'cancelled, a supplier\'s bill stands',
          stay({'gone': 'cancelled', 'kept': 'bill'}),
          'Invoice MF-INV-270104-100044 was cancelled',
          bill
        ),
        (
          'cancelled by the server',
          stay({'gone': 'deleted', 'by': 'sync'},
              status: ComponentStatus.cancelled),
          null,
          gone
        ),
        (
          'a second record of a stay',
          stay({'twin': 'c9', 'by': 'sync'},
              status: ComponentStatus.cancelled),
          null,
          twin
        ),
        (
          'the sale moved to another booking: no promise that it comes back',
          stay({'gone': 'moved', 'by': 'sync', 'prev': 'draft'},
              status: ComponentStatus.cancelled),
          null,
          moved
        ),
        ('nothing the matter', stay(const {}), null, null),
      ]) {
        testWidgets(name, (t) async {
          await window(t, booking);
          expect(find.byType(StayMismatchFlag),
              flag == null ? findsNothing : findsOneWidget);
          if (flag != null) expect(find.text(flag), findsOneWidget);
          for (final s in [desk, bill, gone, twin, moved]) {
            expect(find.text(s), s == sentence ? findsOneWidget : findsNothing,
                reason: s);
          }
          expect(find.text('Cancelled on the booking. Change it there.'),
              findsNothing);
          // Whatever the machine did, the desk can go to the booking.
          expect(_inDialog(find.text('Open booking')), findsOneWidget);
        });
      }
    });

    group('its history', () {
      final stay = invoiceBooking('MF-BKG-270104-100033',
          names: 'Adeel Sample',
          checkIn: '2027-01-10',
          checkOut: '2027-01-17',
          ops: checkedInOps('2027-01-10', DateTime.utc(2027, 1, 10, 8, 40)));
      final entries = <Map<String, dynamic>>[
        {
          'what': 'Hotel stay changed from invoice MF-INV-270104-100033',
          'detail': 'Two stays changed',
          'by': opsEditor.email,
          'at': '2027-01-07T06:05:00.000Z',
          'componentIds': ['inv1', 'inv2'],
          'changes': [
            {
              'componentId': 'inv1',
              'field': 'checkOut',
              'from': '2027-01-15',
              'to': '2027-01-17',
            },
            {
              'componentId': 'inv2',
              'field': 'rooms',
              'from': '1',
              'to': '4',
            },
            {
              'componentId': 'inv1',
              'field': 'travellers',
              'from': 'Adeel Sample · ZZ0000001',
              'to': 'Adeel Sample\nSana Sample',
            },
          ],
        },
        {
          'what': 'Invoice MF-INV-270104-100033 says something else',
          'detail': 'Rooms 3',
          'by': 'automatic check',
          'at': '2027-01-10T08:55:00.000Z',
          'componentIds': ['inv1'],
        },
        {
          'what': 'Booking created',
          'detail': '',
          'by': opsEditor.email,
          'at': '2027-01-04T07:12:00.000Z',
          'componentIds': ['inv1'],
        },
        // A login no staff record has any more: its address's first part.
        {
          'what': 'Updated Hotel',
          'detail': 'HCN-1',
          'by': 'former.staff@example.test',
          'at': '2027-01-05T07:00:00.000Z',
          'componentIds': ['inv1'],
        },
      ];

      /// The lines under HISTORY, from the top.
      List<String> lines(WidgetTester t) {
        final heading = t.getRect(find.text('HISTORY')).bottom;
        final found = [
          for (final e in _inDialog(find.byType(Text)).evaluate())
            if ((e.widget as Text).data case final String words)
              (words: words, top: t.getRect(find.byWidget(e.widget)).top),
        ]
            .where((l) =>
                l.top >= heading &&
                !['Open booking', 'Close', 'Mark checked out']
                    .contains(l.words))
            .toList()
          ..sort((a, b) => a.top.compareTo(b.top));
        return [for (final l in found) l.words];
      }

      testWidgets('the board\'s presses and the booking\'s changes, newest '
          'first, each once, and only what changed on this stay', (t) async {
        final asked =
            await window(t, stay, timeline: () async => entries);
        // Who: the staff record's name, as the board's own presses say it;
        // an address no record has keeps its first part.
        expect(lines(t), [
          '13:55 · Invoice MF-INV-270104-100033 says something else · '
              'automatic check',
          'Rooms 3',
          '13:40 · Marked checked in · Sana K.',
          '7 Jan, 11:05 · Hotel stay changed from invoice '
              'MF-INV-270104-100033 · Sana K.',
          'Check-out 15 Jan 2027 › 17 Jan 2027',
          'Guest names Adeel Sample › Adeel Sample, Sana Sample',
          '5 Jan, 12:00 · Updated Hotel · former.staff',
          'HCN-1',
          '4 Jan, 12:12 · Booking created · Sana K.',
        ]);
        expect(asked.timeline, ['MF-BKG-270104-100033#inv1']);
        // One read each, however long the window stays open.
        for (var i = 0; i < 3; i++) {
          await t.pump(const Duration(seconds: 30));
        }
        expect(asked.timeline, hasLength(1));
        expect(asked.invoice, hasLength(1));
      });

      testWidgets('it could not be read: it says so, and the presses still '
          'show', (t) async {
        await window(t, stay,
            timeline: () => Future.error(StateError('offline')));
        expect(lines(t), [
          'The changes made on the booking could not be loaded.',
          '13:40 · Marked checked in · Sana K.',
        ]);
      });

      testWidgets('nothing yet, and while it loads', (t) async {
        final gate = Completer<List<Map<String, dynamic>>>();
        await window(
            t,
            invoiceBooking('MF-BKG-270102-100011',
                checkIn: '2027-01-12', checkOut: '2027-01-15'),
            timeline: () => gate.future);
        expect(find.text('Loading…'), findsOneWidget);
        gate.complete(const []);
        await _settle(t);
        expect(find.text('Loading…'), findsNothing);
        expect(find.text('No changes yet.'), findsOneWidget);
      });
    });

    testWidgets('the history is read once more after Open booking: what was '
        'changed there belongs in it', (t) async {
      final entries = <Map<String, dynamic>>[];
      final asked = await window(
          t,
          invoiceBooking('MF-BKG-270102-100011',
              checkIn: '2027-01-12', checkOut: '2027-01-15'),
          height: 900,
          timeline: () async => [...entries]);
      expect(find.text('No changes yet.'), findsOneWidget);
      await t.tap(_inDialog(find.text('Open booking')));
      await _settle(t);
      expect(asked.timeline, hasLength(1));
      entries.add({
        'what': 'Updated Hotel',
        'by': 'omar.farooq@example.test',
        'at': '2027-01-10T09:09:00.000Z',
        'changes': [
          {
            'componentId': 'inv1',
            'field': 'mealPlan',
            'from': 'Breakfast',
            'to': 'Half board',
          },
        ],
      });
      Navigator.of(t.element(find.byType(Dialog).last)).pop();
      await _settle(t);
      expect(asked.timeline, hasLength(2));
      expect(find.text('14:09 · Updated Hotel · omar.farooq'),
          findsOneWidget);
      expect(find.text('Meal plan Breakfast › Half board'), findsOneWidget);
    });

    testWidgets('a stay of the List\'s older dates opens from their own range, '
        'not from the board\'s', (t) async {
      final old = invoiceBooking('MF-BKG-261101-200010',
          names: 'Old Sample', checkIn: '2026-11-10', checkOut: '2026-11-14');
      const key = '2026-10-17|2027-01-29';
      await window(t, old, rangeKey: key, ranges: {
        key: [old],
      });
      expect(_inDialog(find.text('Old Sample')), findsWidgets);
      expect(find.text('This stay is no longer on the board.'), findsNothing);

      // Without that range the board does not have it.
      await t.pumpWidget(const SizedBox.shrink());
      await window(t, old, ranges: {
        key: [old],
      });
      expect(find.text('This stay is no longer on the board.'),
          findsOneWidget);
    });

    for (final (w, dark) in [
      for (final w in [1144.0, 984.0, 607.0, 358.0, 328.0])
        for (final dark in [false, true]) (w, dark),
    ]) {
      testWidgets('W $w${dark ? ' at night' : ''}: long names and a long '
          'history, nothing cut, nothing sideways', (t) async {
        final b = sampleInvoiceDay()
            .firstWhere((b) => b.number == 'MF-BKG-270104-100033');
        await window(t, b,
            w: w,
            dark: dark,
            height: w < 608 ? 844 : 900,
            timeline: () async => [
                  for (var i = 0; i < 12; i++)
                    {
                      'what': 'Hotel stay changed from invoice '
                          'MF-INV-270104-100033',
                      'by': 'muhammad.abdullah.khan.sample@example.test',
                      'at': '2027-01-0${1 + i % 9}T0${i % 10}:05:00.000Z',
                      'changes': [
                        {
                          'componentId': 'inv1',
                          'field': 'hotelName',
                          'from': 'Sample Towers',
                          'to': 'Sample Clock Tower Residences and '
                              'Conference Centre',
                        },
                      ],
                    },
                ]);
        expect(t.takeException(), isNull);
        _expectNothingCutInDialogs(t, 'W $w');
        final page = t.getRect(find.byType(Dialog));
        for (final e in find
            .descendant(
                of: find.byType(Dialog), matching: find.byType(RichText))
            .evaluate()) {
          final r = t.getRect(find.byElementPredicate((x) => identical(x, e)));
          expect(r.left, greaterThanOrEqualTo(page.left));
          expect(r.right, lessThanOrEqualTo(page.right + .1));
        }
        // The last line of the history can be reached.
        await t.ensureVisible(
            find.textContaining('muhammad.abdullah.khan.sample').last);
        await t.pump();
        expect(t.takeException(), isNull);
        // Presses a finger high.
        for (final label in ['Close', 'Mark checked out', 'Open booking']) {
          final button = find.ancestor(
              of: _inDialog(find.text(label)),
              matching: find.byWidgetPredicate((x) => x is ButtonStyleButton));
          expect(t.getSize(button.first).height, greaterThanOrEqualTo(44),
              reason: label);
        }
      });
    }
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
