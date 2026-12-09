// The Transport dispatch dialogs (design 5.4, stream B): the trip dialog,
// the reason and note dialogs it opens, the driver dialog in its three
// modes and the owner's saved drivers, all pressed through the real
// board and the fake writer of 4.4, which runs the real planOps.
//
// What these pin:
//  - the trip dialog's actions for every step, for an editor and a
//    viewer, and on a cancelled booking; the guessed-zone, rescheduled
//    and older-line notes; Open booking;
//  - every reason dialog refuses an empty reason, and each press sends
//    its command with the reason and reads its own success words;
//  - the driver dialog: saved drivers (an inactive one never offered),
//    recent drivers only from lines with a name AND a phone, a new
//    driver, the form's own refusals (a driver without a phone never
//    goes out), the owner's "Also add to saved drivers", the busy hint
//    counting a trip of another department while naming nothing of it;
//    name mode on a phone-only trip; change and remove;
//  - the owner's saved drivers: add, edit, the active switch and delete
//    reach editDrivers, and a refused write reads "Only the owner can
//    change the saved drivers.";
//  - Add a note sends addNote; Undo cancel only while nothing has saved
//    the booking since the board's cancel (data C2);
//  - repair round 1: while a press is written the primary reads Saving…
//    and every press button waits (5.1.3); the Assign dialog of a trip
//    whose local clock falls on another date names that date (C10); a
//    closed trip with no driver reads `No driver was assigned` (1.9); the
//    driver form scrolls above a phone keyboard; flags on a phone are
//    drawn at 85 % of their size or more (Y42).
//
// No overflow is ignored.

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
import 'package:mavensfly/features/admin/ops/drivers_dialog.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_press.dart';
import 'package:mavensfly/features/admin/ops/ops_plan.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_ui.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';
import 'package:mavensfly/features/admin/ops/transport_dialogs.dart';
import 'package:mavensfly/features/admin/ops/transport_dispatch.dart';

import 'support/fake_ops_writer.dart';
import 'support/ops_sample_days.dart';

// ── Helpers ───────────────────────────────────────────────────────────

void _window(WidgetTester t, double width, [double height = 3000]) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 300));
}

/// Pumps the board in a pane of [pane] px (1192, W 1144, by default)
/// and returns the fake writer.
Future<FakeOpsWriter> _pump(
  WidgetTester t, {
  StaffMember? me,
  List<ConfirmedBooking>? bookings,
  bool extras = false,
  List<SavedDriver> drivers = sampleSavedDrivers,
  double pane = 1192,
  bool dark = false,
  DateTime? now,
  OpsWriter Function(FakeOpsWriter fake)? writer,
}) async {
  final clock = now ?? kTransportNow;
  final list = bookings ?? sampleTransportDay(clock, extras: extras);
  final fake = FakeOpsWriter(list,
      clock: () => clock,
      actor: OpsActor(opsEditor.email, opsEditor.name));
  fake.drivers = [...drivers];
  final OpsWriter writes = writer == null ? fake : writer(fake);
  _window(t, pane);
  if (dark) {
    setConsoleBrightness(true);
    addTearDown(() => setConsoleBrightness(false));
  }
  await t.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me ?? opsEditor)),
      staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
      confirmedBookingsProvider.overrideWith((ref) => fake.bookings),
      opsRangeBookingsProvider.overrideWith(
          (ref, key) => fake.bookings.map((l) => OpsRangeResult(l))),
      transportDriversProvider.overrideWith((ref) => fake.savedDrivers),
      opsClockProvider.overrideWithValue(() => clock),
      opsWriterProvider.overrideWithValue(writes),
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

/// A writer that holds every press until [release], so a test can look
/// at the dialog while the write runs; then the fake writes it.
class _HeldWriter implements OpsWriter {
  _HeldWriter(this.fake);

  final FakeOpsWriter fake;

  /// Every command received, held or not.
  final List<OpsCommand> received = [];
  final _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<void> run(OpsCommand cmd) async {
    received.add(cmd);
    await _gate.future;
    await fake.run(cmd);
  }

  @override
  Future<void> editDrivers(DriversEdit edit) => fake.editDrivers(edit);
}

/// The size an OpsFlag draws its words at: the width its FittedBox gives
/// them over their own width (1.0 is full size).
double _flagScale(Element flag) {
  RenderBox? fitted;
  void visit(Element e) {
    if (fitted != null) return;
    if (e.widget is FittedBox) {
      fitted = e.renderObject! as RenderBox;
      return;
    }
    e.visitChildElements(visit);
  }

  flag.visitChildElements(visit);
  final box = fitted!;
  final words = (box as RenderObjectWithChildMixin<RenderBox>).child!;
  return box.size.width / words.size.width;
}

/// Every flag on screen is drawn at 85 % of its size or more (Y42).
void _expectFlagsLegible() {
  for (final e in find.byType(OpsFlag).evaluate()) {
    expect(_flagScale(e), greaterThanOrEqualTo(.85),
        reason: (e.widget as OpsFlag).text);
  }
}

/// The paragraph a text widget draws: the widget's own render object,
/// or, under a `semanticsLabel`, the paragraph inside it.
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

/// Whether a copy of [text] on screen was cut short: the console's own
/// check (test/console_dashboards_test.dart, `_cut`).
bool _cut(String text) {
  final ps = find
      .text(text)
      .evaluate()
      .map(_paragraphOf)
      .whereType<RenderParagraph>()
      .toList();
  expect(ps, isNotEmpty, reason: '"$text" is on screen');
  return ps.any((p) => p.didExceedMaxLines);
}

Finder _card(String key) => find.byKey(ValueKey('card-$key'));

/// Opens the trip dialog of [key] by pressing its card.
Future<void> _open(WidgetTester t, String key) async {
  final number = key.split('#').first;
  final f = find.descendant(of: _card(key), matching: find.text(number));
  await t.ensureVisible(f);
  await t.tap(f);
  await _settle(t);
  expect(find.byType(TripDialog), findsOneWidget);
}

Finder _inDialog(Finder f) =>
    find.descendant(of: find.byType(TripDialog), matching: f);

Finder _inAssign(Finder f) =>
    find.descendant(of: find.byType(AssignDriverDialog), matching: f);

/// The words on every button of the trip dialog: the primary, the other
/// actions and the closing ones.
List<String> _dialogButtons(WidgetTester t) => [
      for (final b in t.widgetList<ButtonStyleButton>(
          _inDialog(find.byWidgetPredicate((w) => w is ButtonStyleButton))))
        _wordsOf(t, b),
    ];

String _wordsOf(WidgetTester t, Widget button) {
  final texts = t.widgetList<Text>(
      find.descendant(of: find.byWidget(button), matching: find.byType(Text)));
  return texts.map((x) => x.data ?? x.textSpan?.toPlainText() ?? '').join();
}

Future<void> _close(WidgetTester t) async {
  await t.tap(_inDialog(find.text('Close')));
  await _settle(t);
  expect(find.byType(TripDialog), findsNothing);
}

void _clearSnacks(WidgetTester t) {
  ScaffoldMessenger.of(t.element(find.byType(TransportDispatchSection)))
      .clearSnackBars();
}

const _urgent = kUrgentTrip;
const _assigned = 'MF-BKG-261203-123452#c1'; // Naveed, 16:05
const _onTheWay = kNotedTrip; // Asif, 14:50
const _pickedUp = 'MF-BKG-261207-123456#c1';
const _dropped = 'MF-BKG-261208-123457#c1';
const _completed = 'MF-BKG-261209-123458#c1';
const _noShow = 'MF-BKG-261212-123461#c1';
const _declined = 'MF-BKG-261216-123465#c1';
const _rescheduled = 'MF-BKG-261220-123469#c1';
const _phoneOnly = 'MF-BKG-261217-123466#c1';

/// A small booking with one transport line, for the cases the sample day
/// does not hold.
ConfirmedBooking _booking(
  String number, {
  String customer = 'Rashid Mehmood',
  String dept = 'sales',
  String assignedTo = '',
  BookingStage stage = BookingStage.confirmed,
  ComponentStatus status = ComponentStatus.confirmed,
  Map<String, dynamic> fields = const {},
  Map<String, dynamic> ops = const {},
  DateTime? updatedAt,
}) =>
    ConfirmedBooking(
      number: number,
      stage: stage,
      customerName: customer,
      dept: dept,
      assignedTo: assignedTo,
      createdBy: 'omar.farooq@example.test',
      createdAt: DateTime.utc(2026, 12, 6, 11, 5),
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 7, 9),
      ops: ops,
      components: [
        BookingComponent(
          id: 'c1',
          kind: 'transport',
          status: status,
          supplierName: 'Al Rayyan Transport',
          supplierRef: 'ART-5600',
          startAt: DateTime.utc(2026, 12, 8, 13),
          fields: {
            'vehicle': 'Toyota HiAce',
            'serviceDate': '2026-12-08',
            'pickupTime': '16:30',
            ...fields,
          },
        ),
      ],
    ).rollUp(now: DateTime.utc(2026, 12, 7, 9));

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

  // ── The trip dialog ───────────────────────────────────────────────

  for (final dark in [false, true]) {
    for (final w in [358.0, 328.0]) {
      testWidgets(
          'on a phone (W ${w.toInt()}, ${dark ? 'at night' : 'by day'}) the '
          'trip dialog and the driver dialog fit, nothing cut', (t) async {
        await _pump(t, pane: w + 32, dark: dark);
        await _open(t, _onTheWay);
        expect(t.takeException(), isNull);
        for (final s in [
          'Change driver',
          'Back to Driver assigned',
          'Mark no-show',
          'Cancel trip',
          'Add a note',
          'Open booking',
          'Close',
          'Mark picked up',
          'Flight delayed',
          'HISTORY',
        ]) {
          expect(_cut(s), isFalse, reason: s);
        }
        _expectFlagsLegible();
        await t.tap(_inDialog(find.text('Change driver')));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.byType(AssignDriverDialog), findsOneWidget);
        for (final s in [
          'Change the driver',
          'Naveed Akhtar',
          'Usman Tariq',
          'Go back',
        ]) {
          expect(_cut(s), isFalse, reason: s);
        }
        expect(_cut('Change driver'), isFalse,
            reason: "the dialog's own press");
        expect(_inAssign(find.text('Busy at 16:05')), findsOneWidget);
        _expectFlagsLegible();
      });
    }
  }

  testWidgets('the trip dialog offers what each step allows', (t) async {
    await _pump(t, extras: true);
    final cases = <(String, List<String>)>[
      (_urgent, ['Cancel trip', 'Add a note', 'Open booking', 'Close', 'Assign driver']),
      (_assigned, [
        'Change driver', 'Remove driver', 'Mark no-show', 'Cancel trip',
        'Add a note', 'Open booking', 'Close', 'Mark on the way',
      ]),
      (_onTheWay, [
        'Change driver', 'Back to Driver assigned', 'Mark no-show',
        'Cancel trip', 'Add a note', 'Open booking', 'Close', 'Mark picked up',
      ]),
      (_pickedUp, [
        'Back to On the way', 'Add a note', 'Open booking', 'Close',
        'Mark dropped',
      ]),
      (_dropped, [
        'Back to Picked up', 'Add a note', 'Open booking', 'Close',
        'Mark completed',
      ]),
      (_completed, ['Back to Dropped', 'Add a note', 'Open booking', 'Close']),
      (_noShow, ['Undo no-show', 'Add a note', 'Open booking', 'Close']),
      (kBoardCancelledTrip,
          ['Undo cancel', 'Add a note', 'Open booking', 'Close']),
      (_declined, ['Add a note', 'Open booking', 'Close']),
    ];
    for (final (key, buttons) in cases) {
      await _open(t, key);
      expect(_dialogButtons(t), buttons, reason: key);
      expect(t.takeException(), isNull);
      await _close(t);
    }
    // A declined line says where to change it.
    await _open(t, _declined);
    expect(
        _inDialog(find.text('The supplier declined this service. Change it '
            'on the booking.')),
        findsOneWidget);
    await _close(t);
  });

  testWidgets('a viewer reads the facts and the history, and only Open '
      'booking and Close', (t) async {
    await _pump(t, me: opsAccounts);
    await _open(t, _onTheWay);
    expect(_dialogButtons(t), ['Open booking', 'Close']);
    expect(_inDialog(find.text('OTHER ACTIONS')), findsNothing);
    expect(_inDialog(find.text('HISTORY')), findsOneWidget);
    // Newest first, with the stamp's own clock.
    expect(_inDialog(find.text('14:15 · Marked on the way · Sana K.')),
        findsOneWidget);
    expect(_inDialog(find.text('7 Dec, 18:15 · Assigned Asif Javed · Sana K.')),
        findsOneWidget);
    expect(_inDialog(find.text('Flight delayed')), findsOneWidget);
  });

  testWidgets('a cancelled booking offers only Add a note and Open booking',
      (t) async {
    final b = _booking('MF-BKG-261231-123481',
        stage: BookingStage.cancelled,
        fields: const {
          'pickupPoint': 'Jeddah Airport',
          'dropPoint': 'Makkah · Hilton Suites',
        });
    await _pump(t, bookings: [b]);
    await _open(t, 'MF-BKG-261231-123481#c1');
    expect(_dialogButtons(t),
        ['Add a note', 'Open booking', 'Close']);
    expect(_inDialog(find.text('Booking cancelled')), findsOneWidget);
  });

  testWidgets('the facts of a trip, with the guessed-zone note', (t) async {
    final b = _booking('MF-BKG-261231-123482',
        fields: const {
          'pickupPoint': 'Grand Palace Hotel',
          'dropPoint': 'City Centre Tower',
          'route': 'Hotel to city centre',
          'driverName': 'Kamran Shah',
        });
    await _pump(t, bookings: [b]);
    await _open(t, 'MF-BKG-261231-123482#c1');
    expect(_inDialog(find.text('Tue 8 Dec, 16:30, Saudi time')), findsOneWidget);
    expect(_inDialog(find.text('Kamran Shah · phone not entered')),
        findsOneWidget);
    expect(_inDialog(find.text('Hotel to city centre')), findsOneWidget);
    expect(
        _inDialog(find.text('Saudi time is a guess: no airport and no known '
            'place was found on this trip. Fill in the Airport field on the '
            'booking so the board and the alert use the right clock.')),
        findsOneWidget);
    expect(_inDialog(find.text('No changes from the board yet.')),
        findsOneWidget);
    expect(_inDialog(find.text('Open booking')), findsOneWidget);
  });

  testWidgets('a Lahore trip gives both clocks; an older line says how its '
      'time is read', (t) async {
    // Saved before 8 Dec: no clock text, the voucher reads startAt.
    final older = ConfirmedBooking(
      number: 'MF-BKG-261231-123483',
      customerName: 'Rashid Mehmood',
      dept: 'sales',
      updatedAt: DateTime.utc(2026, 12, 7, 9),
      components: [
        BookingComponent(
          id: 'c1',
          kind: 'transport',
          status: ComponentStatus.confirmed,
          startAt: DateTime.utc(2026, 12, 8, 9, 30), // 14:30 Pakistan
          fields: const {
            'pickupPoint': 'Makkah · Anjum Hotel',
            'dropPoint': 'Jeddah Airport',
          },
        ),
      ],
    ).rollUp(now: DateTime.utc(2026, 12, 7, 9));
    await _pump(t,
        bookings: [...sampleTransportDay(kTransportNow, extras: true), older]);
    await _open(t, 'MF-BKG-261214-123463#c1');
    expect(
        _inDialog(find.text(
            'Tue 8 Dec, 19:00, Pakistan time (Tue 8 Dec, 17:00 Saudi time)')),
        findsOneWidget);
    await _close(t);
    await _open(t, 'MF-BKG-261231-123483#c1');
    expect(
        _inDialog(find.text('Time as printed on the voucher. This trip was '
            'saved before 8 Dec 2026, so the board reads that time as Saudi '
            'time.')),
        findsOneWidget);
  });

  testWidgets('a step marked before the trip was moved says so (C14)',
      (t) async {
    await _pump(t, extras: true);
    await _open(t, _rescheduled);
    expect(
        _inDialog(find.text('Marked no-show on 7 Dec before the trip was moved '
            'to 8 Dec on the booking. The board starts it again from Driver '
            'assigned.')),
        findsOneWidget);
  });

  testWidgets('a closed trip that never had a driver says so (1.9)',
      (t) async {
    await _pump(t);
    await _open(t, kBoardCancelledTrip);
    expect(_inDialog(find.text('No driver was assigned')), findsOneWidget);
    expect(_inDialog(find.text('None yet')), findsNothing);
  });

  testWidgets('at 22:30 Saudi time the Assign dialog of the 00:30 Lahore '
      'trip names its own date, not today (C10)', (t) async {
    await _pump(t, extras: true, now: DateTime.utc(2026, 12, 8, 19, 30));
    // On Today's board (22:30 Saudi time), its clock in Pakistan time on
    // Wednesday 9 December.
    const c10 = 'MF-BKG-261218-123467#c1';
    final assign = find.descendant(
        of: _card(c10), matching: find.text('Assign driver'));
    await t.ensureVisible(assign);
    await t.tap(assign);
    await _settle(t);
    expect(
        _inAssign(find.text('00:30 · Gulberg III, Lahore › Allama Iqbal '
            'International Airport · Wed 9 Dec')),
        findsOneWidget);
    expect(_inAssign(find.textContaining('today')), findsNothing);
    await t.tap(_inAssign(find.text('Go back')));
    await _settle(t);
    // A Saudi trip of the same board day still reads its day words.
    const saudi = 'MF-BKG-261202-123451#c1';
    final other = find.descendant(
        of: _card(saudi), matching: find.text('Assign driver'));
    await t.ensureVisible(other);
    await t.tap(other);
    await _settle(t);
    expect(
        _inAssign(find.text('20:25 · Makkah · Hilton Suites › Jeddah Airport '
            '· today')),
        findsOneWidget);
  });

  // ── Reason dialogs ────────────────────────────────────────────────

  testWidgets('L12: closing the dialog while a press is written still shows '
      'its result', (t) async {
    late _HeldWriter held;
    final fake = await _pump(t, writer: (f) => held = _HeldWriter(f));
    await _open(t, _assigned);
    await t.tap(_inDialog(find.widgetWithText(FilledButton, 'Mark on the way')));
    await t.pump();
    await t.tap(_inDialog(find.text('Close')));
    await _settle(t);
    expect(find.byType(TripDialog), findsNothing);
    held.release();
    await _settle(t);
    expect(fake.commands, hasLength(1));
    expect(find.text('Marked on the way · 14:20'), findsOneWidget);
  });

  testWidgets('L12: a refusal shows too after the dialog is closed',
      (t) async {
    late _HeldWriter held;
    final fake = await _pump(t, writer: (f) => held = _HeldWriter(f));
    fake.failNext = Exception('[cloud_firestore/permission-denied] Missing '
        'or insufficient permissions.');
    await _open(t, _assigned);
    await t.tap(_inDialog(find.widgetWithText(FilledButton, 'Mark on the way')));
    await t.pump();
    await t.tap(_inDialog(find.text('Close')));
    await _settle(t);
    held.release();
    await _settle(t);
    expect(find.text(kOpsDeniedText), findsOneWidget);
  });

  testWidgets('while a press is written the primary reads Saving… and every '
      'press button waits (5.1.3)', (t) async {
    late _HeldWriter held;
    final fake = await _pump(t, writer: (f) => held = _HeldWriter(f));
    await _open(t, _assigned);
    await t.tap(_inDialog(find.widgetWithText(FilledButton, 'Mark on the way')));
    await t.pump();
    final saving = _inDialog(find.widgetWithText(FilledButton, 'Saving…'));
    expect(saving, findsOneWidget);
    expect(t.widget<FilledButton>(saving).onPressed, isNull);
    ButtonStyleButton button(String words) => t.widget<ButtonStyleButton>(
        _inDialog(find.ancestor(
            of: find.text(words),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton))));
    for (final words in [
      'Change driver',
      'Remove driver',
      'Mark no-show',
      'Cancel trip',
      'Add a note',
    ]) {
      expect(button(words).onPressed, isNull, reason: words);
    }
    // Leaving the dialog never waits for a write.
    expect(button('Open booking').onPressed, isNotNull);
    expect(button('Close').onPressed, isNotNull);
    await t.tap(saving, warnIfMissed: false);
    await t.tap(_inDialog(find.text('Remove driver')), warnIfMissed: false);
    await t.pump();
    expect(held.received, hasLength(1));
    expect(find.text('Remove the driver?'), findsNothing);
    held.release();
    await _settle(t);
    expect(fake.commands, hasLength(1));
    expect(find.text('Marked on the way · 14:20'), findsOneWidget);
    // The trip is On the way now; its next press is free again.
    expect(t.widget<FilledButton>(
            _inDialog(find.widgetWithText(FilledButton, 'Mark picked up')))
        .onPressed,
        isNotNull);
  });

  testWidgets('every reason dialog needs a reason, then sends its command',
      (t) async {
    final fake = await _pump(t);
    final cases = <(String, String, String, String, String, OpsAction)>[
      (_assigned, 'Remove driver', 'Remove the driver?', 'Remove driver',
          'Driver removed', OpsAction.tripBack),
      (_onTheWay, 'Back to Driver assigned', 'Move back to Driver assigned?',
          'Move back', 'Moved back to Driver assigned', OpsAction.tripBack),
      (_pickedUp, 'Back to On the way', 'Move back to On the way?',
          'Move back', 'Moved back to On the way', OpsAction.tripBack),
      (_completed, 'Back to Dropped', 'Move back to Dropped?', 'Move back',
          'Moved back to Dropped', OpsAction.tripBack),
      (_noShow, 'Undo no-show', 'Undo the no-show?', 'Undo no-show',
          'No-show undone', OpsAction.tripBack),
      ('MF-BKG-261204-123453#c1', 'Mark no-show', 'Mark this trip as no-show?',
          'Mark no-show', 'Marked no-show', OpsAction.tripNoShow),
      (_urgent, 'Cancel trip', 'Cancel this trip?', 'Cancel trip',
          'Trip cancelled', OpsAction.cancelLine),
      (kBoardCancelledTrip, 'Undo cancel', 'Undo the cancel?', 'Undo cancel',
          'Cancel undone', OpsAction.undoCancel),
    ];
    for (final (key, button, title, action, success, op) in cases) {
      await _open(t, key);
      await t.tap(_inDialog(find.text(button)));
      await _settle(t);
      expect(find.text(title), findsOneWidget, reason: title);
      final reasonDialog = find.ancestor(
          of: find.text(title), matching: find.byType(AlertDialog));
      final press = find.descendant(
          of: reasonDialog,
          matching: find.widgetWithText(FilledButton, action));
      await t.tap(press);
      await _settle(t);
      expect(find.text('Write a short reason first.'), findsOneWidget,
          reason: title);
      final sent = fake.commands.length;
      await t.enterText(
          find.descendant(of: reasonDialog, matching: find.byType(TextField)),
          '  Checked with the driver  ');
      await t.tap(press);
      await _settle(t);
      expect(find.text(title), findsNothing);
      expect(fake.commands, hasLength(sent + 1), reason: title);
      final cmd = fake.commands.last;
      expect(cmd.action, op, reason: title);
      expect(cmd.reason, 'Checked with the driver', reason: title);
      expect(find.text(success), findsOneWidget, reason: success);
      _clearSnacks(t);
      await _settle(t);
      await _close(t);
    }
    // The urgent trip is cancelled now, and says so.
    expect(
        find.descendant(
            of: _card(_urgent),
            matching: find.text('Checked with the driver')),
        findsOneWidget);
  });

  testWidgets('the reason dialogs say what the press does', (t) async {
    await _pump(t);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Cancel trip')));
    await _settle(t);
    expect(
        find.text('The transport line on booking MF-BKG-261201-123450 is '
            'marked Cancelled, and no voucher can be issued for it.'),
        findsOneWidget);
    await t.tap(find.text('Go back'));
    await _settle(t);
    await _close(t);

    await _open(t, kBoardCancelledTrip);
    await t.tap(_inDialog(find.text('Undo cancel')));
    await _settle(t);
    expect(
        find.text('The line goes back to Confirmed with the transport '
            'company.'),
        findsOneWidget);
    await t.tap(find.text('Go back'));
    await _settle(t);
    await _close(t);

    await _open(t, _noShow);
    await t.tap(_inDialog(find.text('Undo no-show')));
    await _settle(t);
    expect(find.text('The trip goes back to On the way.'), findsOneWidget);
    await t.tap(find.text('Go back'));
    await _settle(t);
    await _close(t);

    await _open(t, _assigned);
    await t.tap(_inDialog(find.text('Remove driver')));
    await _settle(t);
    expect(
        find.text("The trip goes back to Requested, and the driver's name and "
            'phone are taken off the booking.'),
        findsOneWidget);
  });

  // ── The driver dialog ─────────────────────────────────────────────

  testWidgets('assign a saved driver: the inactive one is not offered',
      (t) async {
    final fake = await _pump(t);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Assign driver')));
    await _settle(t);
    expect(find.text('Assign a driver'), findsOneWidget);
    expect(
        _inAssign(find.text('16:00 · Jeddah Airport › Makkah · Al Safa '
            'Heights · today')),
        findsOneWidget);
    expect(_inAssign(find.text('SAVED DRIVERS')), findsOneWidget);
    expect(_inAssign(find.text('Naveed Akhtar')), findsOneWidget);
    expect(_inAssign(find.text('Usman Tariq')), findsOneWidget);
    expect(_inAssign(find.text('Imran Yousaf')), findsNothing);
    expect(_inAssign(find.text('Also add to saved drivers')), findsNothing);
    await t.tap(_inAssign(find.text('Naveed Akhtar')));
    await _settle(t);
    await t.tap(_inAssign(find.widgetWithText(FilledButton, 'Assign driver')));
    await _settle(t);
    expect(find.byType(AssignDriverDialog), findsNothing);
    final cmd = fake.commands.single;
    expect(cmd.action, OpsAction.assignDriver);
    expect(cmd.driver!.name, 'Naveed Akhtar');
    expect(cmd.driver!.phone, '+92 312 0000000');
    expect(find.text('Driver assigned · Naveed Akhtar'), findsOneWidget);
    // The trip dialog shows the result at once.
    expect(_inDialog(find.text('Naveed Akhtar · +92 312 0000000')),
        findsOneWidget);
    expect(fake.driverEdits, isEmpty);
  });

  testWidgets('recent drivers come only from lines with a name and a phone',
      (t) async {
    final nameOnly = _booking('MF-BKG-261231-123484',
        fields: const {
          'pickupPoint': 'Makkah · Anjum Hotel',
          'dropPoint': 'Madinah · The Oberoi',
          'driverName': 'Javed Name Only',
        });
    await _pump(t, bookings: [
      ...sampleTransportDay(kTransportNow, extras: true),
      nameOnly,
    ]);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Assign driver')));
    await _settle(t);
    expect(_inAssign(find.text('RECENT DRIVERS')), findsOneWidget);
    expect(_inAssign(find.text('Fahad Iqbal')), findsOneWidget);
    expect(_inAssign(find.text('Asif Javed')), findsOneWidget);
    expect(_inAssign(find.text('Javed Name Only')), findsNothing);
    // A saved driver, inactive, is never "recent" either.
    expect(_inAssign(find.text('Imran Yousaf')), findsNothing);
    // Kamran's name was removed by a booking edit: phone only now.
    expect(_inAssign(find.text('Kamran Ali')), findsNothing);
  });

  testWidgets('the driver form refuses in its own words, and a typed driver '
      'is assigned', (t) async {
    final fake = await _pump(t);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Assign driver')));
    await _settle(t);
    final press = _inAssign(find.widgetWithText(FilledButton, 'Assign driver'));
    Finder field(String label) =>
        _inAssign(find.widgetWithText(TextField, label));

    await t.tap(press);
    await _settle(t);
    expect(_inAssign(find.text('Choose a driver, or write a new one.')),
        findsOneWidget);

    await t.enterText(field('Phone *'), '+92 345 0000099');
    await _settle(t);
    await t.tap(press);
    await _settle(t);
    expect(_inAssign(find.text("Write the driver's name.")), findsOneWidget);

    await t.enterText(field('Driver name *'), 'Bilal Hussain');
    await t.enterText(field('Phone *'), '12345');
    await _settle(t);
    await t.tap(press);
    await _settle(t);
    expect(
        _inAssign(find.text('Write a phone number with at least 7 digits.')),
        findsOneWidget);
    // A typed driver without a phone never goes out.
    expect(fake.commands, isEmpty);

    // Letters are not let into the phone (1.10).
    await t.enterText(field('Phone *'), '+92 (345) 0000-099 ext');
    await _settle(t);
    expect(
        t.widget<TextField>(field('Phone *')).controller!.text,
        '+92 (345) 0000-099 ');
    await t.enterText(field('Vehicle (optional)'), 'Toyota Coaster');
    await t.tap(press);
    await _settle(t);
    final cmd = fake.commands.single;
    expect(cmd.driver!.name, 'Bilal Hussain');
    expect(cmd.driver!.phone, '+92 (345) 0000-099');
    expect(cmd.driver!.vehicle, 'Toyota Coaster');
    expect(find.text('Driver assigned · Bilal Hussain'), findsOneWidget);
  });

  testWidgets('typing a new driver clears the choice, choosing clears the '
      'typing', (t) async {
    await _pump(t);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Assign driver')));
    await _settle(t);
    Finder radio(String name) => find.descendant(
        of: find.ancestor(
            of: _inAssign(find.text(name)), matching: find.byType(ListTile)),
        matching: find.byIcon(Icons.radio_button_checked));
    await t.tap(_inAssign(find.text('Usman Tariq')));
    await _settle(t);
    expect(radio('Usman Tariq'), findsOneWidget);
    await t.enterText(
        _inAssign(find.widgetWithText(TextField, 'Driver name *')), 'Bilal');
    await _settle(t);
    expect(radio('Usman Tariq'), findsNothing);
    await t.tap(_inAssign(find.text('Usman Tariq')));
    await _settle(t);
    expect(radio('Usman Tariq'), findsOneWidget);
    expect(
        t
            .widget<TextField>(
                _inAssign(find.widgetWithText(TextField, 'Driver name *')))
            .controller!
            .text,
        '');
  });

  testWidgets('an owner can also save a typed driver to the list', (t) async {
    final fake = await _pump(t, me: opsOwner);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Assign driver')));
    await _settle(t);
    expect(_inAssign(find.text('Also add to saved drivers')), findsOneWidget);
    await t.enterText(
        _inAssign(find.widgetWithText(TextField, 'Driver name *')),
        'Bilal Hussain');
    await t.enterText(
        _inAssign(find.widgetWithText(TextField, 'Phone *')), '+92 345 0000099');
    await t.tap(_inAssign(find.widgetWithText(FilledButton, 'Assign driver')));
    await _settle(t);
    expect(fake.commands.single.action, OpsAction.assignDriver);
    final edit = fake.driverEdits.single as AddDriver;
    expect(edit.driver.name, 'Bilal Hussain');
    expect(edit.driver.phone, '+92 345 0000099');
    expect(fake.drivers.map((d) => d.name), contains('Bilal Hussain'));
    expect(find.byType(AssignDriverDialog), findsNothing);
  });

  testWidgets('an owner who unticks the box saves the trip only', (t) async {
    final fake = await _pump(t, me: opsOwner);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Assign driver')));
    await _settle(t);
    await t.tap(_inAssign(find.text('Also add to saved drivers')));
    await t.enterText(
        _inAssign(find.widgetWithText(TextField, 'Driver name *')),
        'Bilal Hussain');
    await t.enterText(
        _inAssign(find.widgetWithText(TextField, 'Phone *')), '+92 345 0000099');
    await t.tap(_inAssign(find.widgetWithText(FilledButton, 'Assign driver')));
    await _settle(t);
    expect(fake.commands, hasLength(1));
    expect(fake.driverEdits, isEmpty);
  });

  testWidgets('the busy hint counts a trip of another department and names '
      'nothing of it (S23)', (t) async {
    // Usman at 16:30 on a Hotels booking the editor cannot see.
    final hidden = _booking('MF-BKG-261231-123485',
        customer: 'Hidden Customer Name',
        dept: 'hotels',
        fields: const {
          'pickupPoint': 'Makkah · Hidden Hotel',
          'dropPoint': 'Jeddah Airport',
          'driverName': 'Usman Tariq',
          'driverContact': '+92 333 0000000',
        });
    await _pump(t,
        bookings: [...sampleTransportDay(kTransportNow), hidden]);
    expect(_card('MF-BKG-261231-123485#c1'), findsNothing);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Assign driver')));
    await _settle(t);
    expect(_inAssign(find.text('3 trips that day · 10:15, 16:30, 18:30')),
        findsOneWidget);
    expect(_inAssign(find.text('Busy at 16:30')), findsOneWidget);
    expect(find.textContaining('Hidden'), findsNothing);
    expect(find.textContaining('MF-BKG-261231-123485'), findsNothing);
  });

  testWidgets('name mode on a phone-only trip opens with the phone filled',
      (t) async {
    final fake = await _pump(t, me: opsOwner, extras: true);
    await _open(t, _phoneOnly);
    await t.tap(_inDialog(find.text("Add the driver's name")));
    await _settle(t);
    expect(_inAssign(find.text("Add the driver's name")), findsOneWidget);
    expect(
        _inAssign(find.text('The phone +92 300 0000000 is on this trip. Choose '
            'the driver it belongs to, or write the name.')),
        findsOneWidget);
    expect(
        t
            .widget<TextField>(
                _inAssign(find.widgetWithText(TextField, 'Phone *')))
            .controller!
            .text,
        '+92 300 0000000');
    await t.enterText(
        _inAssign(find.widgetWithText(TextField, 'Driver name *')),
        'Zafar Iqbal');
    await t.tap(_inAssign(find.text('Also add to saved drivers')));
    await t.tap(_inAssign(find.widgetWithText(FilledButton, 'Save driver')));
    await _settle(t);
    final cmd = fake.commands.single;
    expect(cmd.action, OpsAction.changeDriver);
    expect(cmd.driver!.name, 'Zafar Iqbal');
    expect(cmd.driver!.phone, '+92 300 0000000');
    expect(find.text('Driver name saved · Zafar Iqbal'), findsOneWidget);
    final line = ConfirmedBooking.fromMap(
            'MF-BKG-261217-123466', fake.rawDoc('MF-BKG-261217-123466'))
        .components
        .first;
    expect(line.fields['driverName'], 'Zafar Iqbal');
    expect(line.fields['driverContact'], '+92 300 0000000');
  });

  testWidgets('name mode selects the saved driver with the same phone',
      (t) async {
    final fake = await _pump(t, me: opsOwner, extras: true, drivers: [
      ...sampleSavedDrivers,
      const SavedDriver(
          id: 'd_zafar', name: 'Zafar Iqbal', phone: '+92-300-0000000'),
    ]);
    await _open(t, _phoneOnly);
    await t.tap(_inDialog(find.text("Add the driver's name")));
    await _settle(t);
    expect(
        find.descendant(
            of: find.ancestor(
                of: _inAssign(find.text('Zafar Iqbal')),
                matching: find.byType(ListTile)),
            matching: find.byIcon(Icons.radio_button_checked)),
        findsOneWidget);
    expect(
        t
            .widget<TextField>(
                _inAssign(find.widgetWithText(TextField, 'Phone *')))
            .controller!
            .text,
        '');
    await t.tap(_inAssign(find.widgetWithText(FilledButton, 'Save driver')));
    await _settle(t);
    expect(fake.commands.single.driver!.savedId, 'd_zafar');
    expect(find.text('Driver name saved · Zafar Iqbal'), findsOneWidget);
  });

  testWidgets('change the driver, then remove one', (t) async {
    final fake = await _pump(t);
    await _open(t, _assigned);
    await t.tap(_inDialog(find.text('Change driver')));
    await _settle(t);
    expect(find.text('Change the driver'), findsOneWidget);
    await t.tap(_inAssign(find.text('Usman Tariq')));
    await t.tap(_inAssign(find.widgetWithText(FilledButton, 'Change driver')));
    await _settle(t);
    final change = fake.commands.single;
    expect(change.action, OpsAction.changeDriver);
    expect(change.expectedDriver, 'naveed akhtar|923120000000');
    expect(change.driver!.name, 'Usman Tariq');
    expect(find.text('Driver changed · Usman Tariq'), findsOneWidget);
    expect(_inDialog(find.textContaining('Changed driver to Usman Tariq (was '
            'Naveed Akhtar)')),
        findsOneWidget);
    _clearSnacks(t);
    await _settle(t);

    await t.tap(_inDialog(find.text('Remove driver')));
    await _settle(t);
    await t.enterText(find.byType(TextField).last, 'Driver is unwell');
    await t.tap(find.widgetWithText(FilledButton, 'Remove driver'));
    await _settle(t);
    final remove = fake.commands.last;
    expect(remove.action, OpsAction.tripBack);
    expect(remove.expected, 'driverAssigned');
    expect(remove.expectedDriver, 'usman tariq|923330000000');
    expect(find.text('Driver removed'), findsOneWidget);
    expect(_inDialog(find.text('None yet')), findsOneWidget);
  });

  // ── Saved drivers ─────────────────────────────────────────────────

  testWidgets('manage drivers: add, edit, switch and delete reach '
      'editDrivers', (t) async {
    final fake = await _pump(t, me: opsOwner);
    await t.tap(find.text('Manage drivers'));
    await _settle(t);
    expect(find.text('Saved drivers'), findsOneWidget);
    expect(find.text('Imran Yousaf · inactive'), findsOneWidget);

    // Add.
    await t.tap(find.text('Add a driver'));
    await _settle(t);
    expect(find.text('Add a driver'), findsNWidgets(2));
    await t.tap(find.widgetWithText(FilledButton, 'Save driver'));
    await _settle(t);
    expect(find.text("Write the driver's name."), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Name *'), 'Naveed Akhtar');
    await t.enterText(
        find.widgetWithText(TextField, 'Phone *'), '+92 312 0000000');
    await t.tap(find.widgetWithText(FilledButton, 'Save driver'));
    await _settle(t);
    expect(find.text('A driver with this name and phone is already saved.'),
        findsOneWidget);
    expect(fake.driverEdits, isEmpty);
    await t.enterText(find.widgetWithText(TextField, 'Name *'), 'Sajid Mir');
    await t.enterText(
        find.widgetWithText(TextField, 'Usual vehicle'), 'Toyota HiAce');
    await t.tap(find.widgetWithText(FilledButton, 'Save driver'));
    await _settle(t);
    final add = fake.driverEdits.single as AddDriver;
    expect(add.driver.name, 'Sajid Mir');
    expect(find.text('Driver list saved'), findsOneWidget);
    expect(find.text('Sajid Mir'), findsOneWidget);

    // Edit.
    await t.tap(find.byTooltip('Edit Usman Tariq'));
    await _settle(t);
    expect(find.text('Edit Usman Tariq'), findsOneWidget);
    await t.enterText(
        find.widgetWithText(TextField, 'Usual vehicle'), 'Kia Sorento');
    await t.tap(find.widgetWithText(FilledButton, 'Save driver'));
    await _settle(t);
    final update = fake.driverEdits.last as UpdateDriver;
    expect(update.driver.id, 'd_m3x8r4');
    expect(update.driver.vehicle, 'Kia Sorento');

    // The active switch.
    await t.tap(find.descendant(
        of: find.byKey(const ValueKey('saved-driver-d_m3x8q9')),
        matching: find.byType(Switch)));
    await _settle(t);
    final active = fake.driverEdits.last as SetDriverActive;
    expect(active.id, 'd_m3x8q9');
    expect(active.active, isTrue);

    // Delete, after a question.
    await t.tap(find.byTooltip('Delete Naveed Akhtar'));
    await _settle(t);
    expect(find.text('Delete Naveed Akhtar?'), findsOneWidget);
    expect(
        find.text('Trips already assigned keep the name and phone they were '
            'given.'),
        findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Delete'));
    await _settle(t);
    final delete = fake.driverEdits.last as DeleteDriver;
    expect(delete.id, 'd_m3x8k2');
    // Gone from the list; the trips he was given keep his name.
    expect(
        find.descendant(
            of: find.byType(ManageDriversDialog),
            matching: find.text('Naveed Akhtar')),
        findsNothing);
    expect(
        find.descendant(
            of: _card('MF-BKG-261203-123452#c1'),
            matching: find.text('Naveed Akhtar')),
        findsOneWidget);
  });

  testWidgets('the driver form scrolls above a phone keyboard (360 x 640, '
      'keyboard 300 px)', (t) async {
    await _pump(t, me: opsOwner, pane: 360);
    t.view.physicalSize = const Size(360, 640);
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await _settle(t);
    unawaited(showDriverFormDialog(
        t.element(find.byType(TransportDispatchSection)),
        drivers: sampleSavedDrivers,
        editing: sampleSavedDrivers.first));
    await _settle(t);
    expect(t.takeException(), isNull);
    expect(find.text('Edit Naveed Akhtar'), findsOneWidget);
    // Its refusal line too.
    await t.enterText(find.widgetWithText(TextField, 'Name *'), 'X');
    await t.tap(find.widgetWithText(FilledButton, 'Save driver'),
        warnIfMissed: false);
    await _settle(t);
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(find.text("Write the driver's name."), 50,
        scrollable: find
            .descendant(
                of: find.byType(DriverFormDialog),
                matching: find.byType(Scrollable))
            .first);
    expect(find.text("Write the driver's name."), findsOneWidget);
  });

  testWidgets('a refused saved-drivers write names the owner', (t) async {
    final fake = await _pump(t, me: opsOwner);
    await t.tap(find.text('Manage drivers'));
    await _settle(t);
    fake.failNext = Exception('[cloud_firestore/permission-denied] Missing or '
        'insufficient permissions.');
    await t.tap(find.descendant(
        of: find.byKey(const ValueKey('saved-driver-d_m3x8k2')),
        matching: find.byType(Switch)));
    await _settle(t);
    expect(find.text(kDriversDeniedText), findsOneWidget);
    expect(find.text('Only the owner can change the saved drivers.'),
        findsOneWidget);
  });

  // ── Notes and Undo cancel ─────────────────────────────────────────

  testWidgets('Add a note sends addNote and the card shows it', (t) async {
    final fake = await _pump(t);
    await _open(t, _urgent);
    await t.tap(_inDialog(find.text('Add a note')));
    await _settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Add note'));
    await _settle(t);
    expect(find.text('Write a headline first.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Headline *'),
        'Customer called');
    await t.enterText(find.widgetWithText(TextField, 'Details (optional)'),
        'Two extra bags.');
    await t.tap(find.widgetWithText(FilledButton, 'Add note'));
    await _settle(t);
    final cmd = fake.commands.single;
    expect(cmd.action, OpsAction.addNote);
    expect(cmd.noteHeadline, 'Customer called');
    expect(cmd.noteText, 'Two extra bags.');
    expect(find.text('Note added'), findsOneWidget);
    expect(_inDialog(find.text('Customer called')), findsOneWidget);
    await _close(t);
    expect(
        find.descendant(of: _card(_urgent), matching: find.text('Customer called')),
        findsOneWidget);
  });

  testWidgets('Undo cancel only while nothing has saved the booking since '
      '(data C2)', (t) async {
    final cancelAt = DateTime.utc(2026, 12, 8, 7, 40, 12, 500);
    Map<String, dynamic> cancelled(String reason) => {
          'c1': {
            'day': '2026-12-08',
            'statusAt': cancelAt.toIso8601String(),
            'statusBy': 'sana.khalid@example.test',
            'statusByName': 'Sana Khalid',
            'reason': reason,
            'history': [
              {
                'action': 'cancel',
                'from': 'requested',
                'to': 'cancelled',
                'at': cancelAt.toIso8601String(),
                'by': 'sana.khalid@example.test',
                'byName': 'Sana Khalid',
                'reason': reason,
                'prevLineStatus': 'requested',
              },
            ],
          },
        };
    final stillUndoable = _booking('MF-BKG-261231-123486',
        status: ComponentStatus.cancelled,
        fields: const {'pickupPoint': 'Jeddah Airport', 'dropPoint': 'Makkah'},
        ops: cancelled('Moved to another day.'),
        updatedAt: cancelAt);
    final savedSince = _booking('MF-BKG-261231-123487',
        status: ComponentStatus.cancelled,
        fields: const {'pickupPoint': 'Jeddah Airport', 'dropPoint': 'Makkah'},
        ops: cancelled('Moved to another day.'),
        updatedAt: cancelAt.add(const Duration(minutes: 5)));
    final onTheForm = _booking('MF-BKG-261231-123488',
        status: ComponentStatus.cancelled,
        fields: const {'pickupPoint': 'Jeddah Airport', 'dropPoint': 'Makkah'});
    final fake =
        await _pump(t, bookings: [stillUndoable, savedSince, onTheForm]);

    await _open(t, 'MF-BKG-261231-123487#c1');
    expect(_inDialog(find.text('Undo cancel')), findsNothing);
    expect(
        _inDialog(find.text('The booking was changed after this cancel, so the '
            'board cannot undo it safely. Change it on the booking.')),
        findsOneWidget);
    await _close(t);

    await _open(t, 'MF-BKG-261231-123488#c1');
    expect(_inDialog(find.text('Undo cancel')), findsNothing);
    expect(_inDialog(find.text('Cancelled on the booking. Change it there.')),
        findsOneWidget);
    await _close(t);

    await _open(t, 'MF-BKG-261231-123486#c1');
    await t.tap(_inDialog(find.text('Undo cancel')));
    await _settle(t);
    expect(
        find.text('The line goes back to On request with the transport '
            'company.'),
        findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'Customer still travels');
    await t.tap(find.widgetWithText(FilledButton, 'Undo cancel'));
    await _settle(t);
    expect(fake.commands.single.action, OpsAction.undoCancel);
    expect(find.text('Cancel undone'), findsOneWidget);
    final line = ConfirmedBooking.fromMap(
            'MF-BKG-261231-123486', fake.rawDoc('MF-BKG-261231-123486'))
        .components
        .first;
    expect(line.status, ComponentStatus.requested);
  });
}
