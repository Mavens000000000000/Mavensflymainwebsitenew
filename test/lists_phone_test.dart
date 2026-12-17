// The shared table and the Leads list on a phone, and the sideways
// scrollbar on a laptop (the release after 2026-12-08).
//
// What these pin:
//  - a table wider than its box has a scrollbar that is always on
//    show, joined to a real scroll position, in the console's colours
//    by day and at night, with a strip of its own under the table so
//    it lies over neither the last row nor the pager; a table that
//    fits has none; the pinned header and pager still stay put while
//    the rows scroll between them;
//  - with no rows, the message of a wide table is laid out in the box
//    the phone shows, in full, for both kinds of "empty";
//  - on a phone a table in a slot (the toolbar wraps there) lays its
//    rows out in the card and scrolls as one thing inside the slot:
//    one vertical scroller, which a drag at any point of the slot
//    moves both ways, so the search and the pager stay in reach even
//    in 15 to 47 px (the Statement and the quotation list on short
//    phones), on the shared table and on the real Booking CRM from
//    320 x 568 to 390 x 844; an empty message stands whole and is
//    reached the same way;
//  - from 600 px up a pinned table that fits its slot keeps the live
//    row area (never under 80 px, not three rows) and does not
//    scroll as a whole;
//  - the Leads list at 360 and 390 px: nothing overflows, the screen
//    scrolls to every row, the filters sit two to a row at equal
//    widths and 44 px high, no label is cut, the longest option
//    shortens cleanly when chosen and reads in full in the open list;
//  - from 600 px up the Leads layout is the one it was.
//
// Like console_shell_test.dart, these lay text out in the REAL Inter
// files and never ignore an overflow error: with the test font every
// letter is one em wide and a width test would measure another screen.

import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/admin_leads.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

// ── the shared table ────────────────────────────────────────────────

class _Row {
  const _Row(this.id, this.name);
  final String id;
  final String name;
}

List<_Row> _people(int n) =>
    [for (var i = 0; i < n; i++) _Row('r$i', 'Person $i')];

/// Nine flex columns: 9 x 120 px, so the table needs 1080 px and
/// scrolls sideways in anything narrower.
List<AppColumn<_Row>> _wideColumns() => [
      AppColumn(id: 'name', label: 'Customer', text: (r) => r.name),
      for (var i = 1; i < 9; i++)
        AppColumn(id: 'c$i', label: 'Column $i', text: (r) => '${r.id}-$i'),
    ];

void _window(WidgetTester t, double width, double height) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

/// The table in a page that scrolls, with the page padding the
/// console's screens give it.
Widget _inPage(Widget table) => MaterialApp(
      theme: AppTheme.console,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: table,
        ),
      ),
    );

/// The table in a slot with a height, the way a screen that pins its
/// header hands it over.
Widget _inSlot(Widget table, {required double height}) => MaterialApp(
      theme: AppTheme.console,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(height: height, child: table),
          ),
        ),
      ),
    );

/// The sideways scrollbar: the one that is always on show. (On a
/// desktop Material adds its own to the rows; those come and go.)
Finder get _sideways => find
    .byWidgetPredicate((w) => w is Scrollbar && w.thumbVisibility == true);

ScrollPosition _sidewaysPosition(WidgetTester t) =>
    t.widget<Scrollbar>(_sideways).controller!.position;

Color? _thumbColor(WidgetTester t, Set<WidgetState> states) =>
    ScrollbarTheme.of(t.element(_sideways)).thumbColor?.resolve(states);

/// True when the scrollbar under the table painted a thumb in [color].
PaintPattern _paintsThumb(Color color) => paints
  ..something((method, args) =>
      method == #drawRRect &&
      (args[1] as Paint).color.toARGB32() == color.toARGB32());

Finder get _thumbPainter =>
    find.descendant(of: _sideways, matching: find.byType(CustomPaint)).first;

// ── the Leads list ──────────────────────────────────────────────────

const _owner = StaffMember(
  email: '',
  name: 'Owner',
  department: Department.superAdmin,
  role: 'systemAdmin',
);

/// Invented people; the phone numbers are zeros.
List<Lead> _leads({int count = 6}) {
  final now = DateTime.now();
  return [
    for (var i = 0; i < count; i++)
      Lead(
        id: 'sample-$i',
        kind: i.isEven ? LeadKind.inquiry : LeadKind.booking,
        name: 'Lead Number $i',
        phone: '+92 300 000000$i',
        summary: 'Umrah, 4 travellers, 14 nights',
        dept: i.isEven ? 'sales' : 'transport',
        status: LeadStatus.values[i % LeadStatus.values.length],
        createdAt: now.subtract(Duration(hours: 5 * i + 2)),
        raw: {
          'source': i.isEven ? 'microsoft-ads' : 'excel-import',
          if (i == 0) 'campaign': 'Ramadan family packages 2027',
          'service': 'Umrah package with transport',
        },
      ),
  ];
}

/// The Leads screen under a 56 px strip standing in for the top bar,
/// in the console theme, with invented leads and no database.
Future<void> _pumpLeads(WidgetTester t, double width, double height,
    {List<Lead>? leads}) async {
  _window(t, width, height);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_owner)),
      leadsProvider
          .overrideWith((ref) => AsyncValue.data(leads ?? _leads())),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: Theme(
        data: AppTheme.console,
        child: const Scaffold(
          body: Column(children: [
            SizedBox(height: 56),
            Expanded(child: AdminLeadsSection()),
          ]),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

// ── the Booking CRM ─────────────────────────────────────────────────

/// Invented bookings, all confirmed, travelling in the days ahead.
List<ConfirmedBooking> _bookings(int count) {
  final now = DateTime.now();
  return [
    for (var i = 1; i <= count; i++)
      ConfirmedBooking(
        number: 'MF-BKG-SAMPLE-$i',
        customerName: 'Traveller $i',
        stage: BookingStage.confirmed,
        dept: 'sales',
        invoiceNumber: 'MF-INV-$i',
        components: [
          BookingComponent(
            id: 'c1',
            kind: 'hotel',
            status: ComponentStatus.confirmed,
            supplierRef: 'REF$i',
            startAt: now.add(Duration(days: i + 1)),
          ),
        ],
        createdAt: now,
      ).rollUp(now: now),
  ];
}

/// The Booking CRM under the same 56 px strip, with invented bookings
/// and no database. It opens on "Needs attention".
Future<void> _pumpBookingCrm(WidgetTester t, double width, double height,
    {required List<ConfirmedBooking> bookings}) async {
  _window(t, width, height);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_owner)),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
      invoicesProvider.overrideWith((ref) => Stream.value(<InvoiceDoc>[])),
      staffListProvider.overrideWith((ref) => Stream.value(<StaffMember>[])),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: Theme(
        data: AppTheme.console,
        child: const Scaffold(
          body: Column(children: [
            SizedBox(height: 56),
            Expanded(child: AdminBookingCrmSection()),
          ]),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

/// Off "Needs attention" to the lens that shows every booking. The
/// lens bar scrolls sideways; its labels are rich text with a count.
Future<void> _openAllBookings(WidgetTester t) async {
  final all = find.textContaining('All bookings', findRichText: true);
  await t.ensureVisible(all);
  await t.pumpAndSettle();
  await t.tap(all);
  await t.pumpAndSettle();
}

/// The scroller a table in a slot scrolls as a whole in: the first
/// one inside it. With room for the table it has nowhere to go.
ScrollPosition _wholeTable(WidgetTester t) {
  final table = find.byWidgetPredicate((w) => w is AppTable);
  final inside =
      find.descendant(of: table, matching: find.byType(Scrollable));
  // A table laid out whole in a page that scrolls (the Booking CRM on
  // a phone) moves with the page: nothing in it scrolls up and down.
  final own = inside.evaluate().isNotEmpty &&
      t.widget<Scrollable>(inside.first).axisDirection == AxisDirection.down;
  return t
      .state<ScrollableState>(own
          ? inside.first
          : find.ancestor(of: table, matching: find.byType(Scrollable)).first)
      .position;
}

/// Every scroller in the table that moves up and down, or the page's
/// when the table has none of its own.
Finder get _downScrollers {
  final table = find.byWidgetPredicate((w) => w is AppTable);
  bool down(Widget w) =>
      w is Scrollable && w.axisDirection == AxisDirection.down;
  final inside =
      find.descendant(of: table, matching: find.byWidgetPredicate(down));
  return inside.evaluate().isNotEmpty
      ? inside
      : find.ancestor(of: table, matching: find.byWidgetPredicate(down));
}

/// The framed control a closed filter label sits in.
Finder _filterFrame(String closedLabel) => find
    .ancestor(
      of: find.text(closedLabel),
      matching: find.byWidgetPredicate((w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).border != null),
    )
    .first;

/// The Columns control's label, however many columns are hidden.
Finder get _columnsLabel => find.textContaining(RegExp(r'^Columns'));

bool _cut(WidgetTester t, Finder text) =>
    t.renderObject<RenderParagraph>(text).didExceedMaxLines;

void main() {
  setUpAll(() async {
    // As in console_shell_test.dart: google_fonts asks for a family
    // named `Inter_<weight>`; registering the bundled files under
    // those names makes the text as wide here as in the browser.
    Future<void> load(String variant, String file) async {
      final bytes = await File('assets/google_fonts/$file').readAsBytes();
      final loader = FontLoader('Inter_$variant')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }

    await load('regular', 'Inter-Regular.ttf');
    await load('500', 'Inter-Medium.ttf');
    await load('600', 'Inter-SemiBold.ttf');
    await load('700', 'Inter-Bold.ttf');
    await load('800', 'Inter-ExtraBold.ttf');
  });

  setUp(resetTableMemory);

  group('a table wider than its box', () {
    testWidgets('the real Inter files are in use', (t) async {
      _window(t, 1280, 800);
      await t.pumpWidget(_inPage(AppTable<_Row>(
          rows: _people(1), columns: _wideColumns(), rowId: (r) => r.id)));
      // In the test font "Customer" at 10.5 px is 84 px wide.
      expect(t.getSize(find.text('Customer')).width, lessThan(80));
    });

    testWidgets('has a scrollbar that is always on show, joined to a '
        'scroll position with somewhere to go', (t) async {
      _window(t, 1024, 800);
      await t.pumpWidget(_inPage(AppTable<_Row>(
          rows: _people(4), columns: _wideColumns(), rowId: (r) => r.id)));
      await t.pumpAndSettle();

      expect(_sideways, findsOneWidget);
      final position = _sidewaysPosition(t);
      expect(position.axis, Axis.horizontal);
      // 1080 px of columns in a 976 px box.
      expect(position.maxScrollExtent, closeTo(1080 - (1024 - 48), 0.5));
      expect(position.pixels, 0);
      expect(_thumbPainter, _paintsThumb(AppColors.lineStrong));
      expect(t.takeException(), isNull);
    });

    testWidgets('a mouse can drag the thumb to the last column', (t) async {
      _window(t, 1024, 800);
      await t.pumpWidget(_inPage(AppTable<_Row>(
          rows: _people(4), columns: _wideColumns(), rowId: (r) => r.id)));
      await t.pumpAndSettle();

      final box = t.getRect(_sideways);
      // The thumb lies in the strip along the bottom, from the left.
      final mouse = await t.startGesture(
          Offset(box.left + 60, box.bottom - 6),
          kind: PointerDeviceKind.mouse);
      await t.pump();
      await mouse.moveBy(const Offset(400, 0));
      await t.pump();
      await mouse.up();
      await t.pumpAndSettle();

      final position = _sidewaysPosition(t);
      expect(position.pixels, position.maxScrollExtent);
      expect(t.getRect(find.text('Column 8')).right,
          lessThanOrEqualTo(box.right));
    });

    testWidgets('the thumb has its own strip: it lies over neither the '
        'last row nor the pager', (t) async {
      _window(t, 1024, 800);
      // No pager: the last row is the last thing in the card.
      await t.pumpWidget(_inPage(AppTable<_Row>(
          rows: _people(4), columns: _wideColumns(), rowId: (r) => r.id)));
      await t.pumpAndSettle();
      // The thumb paints in the bottom 10 px of the scroller (8 px and
      // a 2 px gap under it).
      expect(t.getRect(find.text('Person 3')).bottom,
          lessThanOrEqualTo(t.getRect(_sideways).bottom - 12));

      // With a pager: its buttons end above the strip too.
      await t.pumpWidget(_inPage(AppTable<_Row>(
          rows: _people(25),
          columns: _wideColumns(),
          rowId: (r) => r.id,
          pageSize: 10)));
      await t.pumpAndSettle();
      expect(t.getRect(find.byTooltip('Next page')).bottom,
          lessThanOrEqualTo(t.getRect(_sideways).bottom - 12));
      expect(t.takeException(), isNull);
    });

    testWidgets('wears the console\'s colours by day and at night',
        (t) async {
      _window(t, 1024, 800);
      Widget table() => _inPage(AppTable<_Row>(
          rows: _people(4), columns: _wideColumns(), rowId: (r) => r.id));
      await t.pumpWidget(table());
      await t.pumpAndSettle();
      expect(_thumbColor(t, {}), AppColors.lineStrong);
      expect(_thumbColor(t, {WidgetState.hovered}), AppColors.textSecondary);
      expect(_thumbColor(t, {WidgetState.dragged}), AppColors.textSecondary);

      consoleBrightness.value = true;
      addTearDown(() => consoleBrightness.value = false);
      await t.pumpWidget(_inPage(const SizedBox()));
      await t.pumpWidget(table());
      await t.pumpAndSettle();
      expect(_thumbColor(t, {}), ConsoleDark.lineStrong);
      expect(_thumbColor(t, {WidgetState.hovered}), ConsoleDark.textSecondary);
      expect(_thumbPainter, _paintsThumb(ConsoleDark.lineStrong));
    });

    testWidgets('a table that fits has no sideways scrollbar', (t) async {
      _window(t, 1440, 900);
      await t.pumpWidget(_inPage(AppTable<_Row>(
          rows: _people(4), columns: _wideColumns(), rowId: (r) => r.id)));
      await t.pumpAndSettle();
      expect(_sideways, findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('the header and the pager stay put while the rows scroll '
        'between them', (t) async {
      _window(t, 1024, 800);
      await t.pumpWidget(_inSlot(
        AppTable<_Row>(
            rows: _people(60),
            columns: _wideColumns(),
            rowId: (r) => r.id,
            pageSize: 30),
        height: 420,
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(_sideways, findsOneWidget);

      final header = t.getRect(find.text('Customer'));
      final pager = t.getRect(find.byTooltip('Next page'));
      final first = t.getRect(find.text('Person 0'));
      // The table ends inside its slot, strip and all.
      expect(t.getRect(_sideways).bottom, lessThanOrEqualTo(24 + 420));
      expect(pager.bottom, lessThanOrEqualTo(t.getRect(_sideways).bottom - 12));
      // There is room, so the table itself has nowhere to scroll.
      expect(_wholeTable(t).maxScrollExtent, 0);

      await t.drag(find.text('Person 2'), const Offset(0, -90));
      await t.pumpAndSettle();
      expect(t.getRect(find.text('Customer')), header);
      expect(t.getRect(find.byTooltip('Next page')), pager);
      expect(t.getRect(find.text('Person 0')).top, lessThan(first.top - 60));
      expect(t.takeException(), isNull);
    });
  });

  group('an empty table on a 390 px phone', () {
    const hint = 'No confirmed booking has an overdue task, a deadline '
        'inside a week, or a supplier still to confirm.';

    testWidgets('with no rows at all, the whole message is on the screen',
        (t) async {
      _window(t, 390, 844);
      await t.pumpWidget(_inPage(AppTable<_Row>(
        rows: const [],
        columns: _wideColumns(),
        rowId: (r) => r.id,
        emptyTitle: 'Nothing needs attention',
        emptyHint: hint,
      )));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      for (final text in ['Nothing needs attention', hint]) {
        final rect = t.getRect(find.text(text));
        expect(rect.left, greaterThanOrEqualTo(24), reason: text);
        expect(rect.right, lessThanOrEqualTo(390 - 24), reason: text);
        expect(_cut(t, find.text(text)), isFalse, reason: text);
      }
      // Nothing to reach sideways, so nothing scrolls sideways.
      expect(_sideways, findsNothing);
    });

    testWidgets('when the search hides every row, the same', (t) async {
      _window(t, 390, 844);
      await t.pumpWidget(_inPage(AppTable<_Row>(
          rows: _people(4), columns: _wideColumns(), rowId: (r) => r.id)));
      await t.pumpAndSettle();
      // On a phone the rows are cards: nothing scrolls sideways.
      expect(_sideways, findsNothing);

      await t.enterText(find.byType(TextField).first, 'zzzz');
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      for (final text in [
        find.text('Nothing matches "zzzz"'),
        find.textContaining('4 rows are loaded'),
        find.text('Clear the search'),
      ]) {
        final rect = t.getRect(text);
        expect(rect.left, greaterThanOrEqualTo(24));
        expect(rect.right, lessThanOrEqualTo(390 - 24));
      }
      expect(_sideways, findsNothing);

      // And the way back still works.
      await t.tap(find.text('Clear the search'));
      await t.pumpAndSettle();
      expect(find.text('Person 0'), findsOneWidget);
      expect(_sideways, findsNothing);
    });
  });

  group('a table in a slot on a phone', () {
    // A phone: a toolbar that wraps to several lines, in a slot the
    // screen pinned its header above.
    Widget phoneTable(
            {required List<_Row> rows,
            required double height,
            int pageSize = 50}) =>
        _inSlot(
          AppTable<_Row>(
            rows: rows,
            columns: _wideColumns(),
            rowId: (r) => r.id,
            pageSize: pageSize,
            exportName: 'test',
            emptyHint: 'They appear here as they are confirmed.',
            toolbarExtras: [
              for (final label in ['Service', 'Status', 'Payment', 'Travel'])
                FilterDropdown<String?>(
                  label: label,
                  value: null,
                  items: const [null, 'Confirmed and paid'],
                  display: (v) => v ?? 'All',
                  onChanged: (_) {},
                ),
            ],
          ),
          height: height,
        );

    testWidgets('lays its rows out in the card and scrolls as one thing, '
        'inside the slot', (t) async {
      _window(t, 390, 844);
      await t.pumpWidget(phoneTable(rows: _people(20), height: 460));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      final table = find.byWidgetPredicate((w) => w is AppTable);
      expect(t.getRect(table).bottom, lessThan(24 + 460 + 0.01));
      // One scroller up and down: the table's. The rows have none of
      // their own to catch a finger.
      expect(_downScrollers, findsOneWidget);
      final whole = _wholeTable(t);
      expect(whole.maxScrollExtent, greaterThan(0));

      await t.drag(find.text('20 rows'), const Offset(0, -20000));
      await t.pumpAndSettle();
      expect(whole.pixels, whole.maxScrollExtent);
      expect(find.text('Person 19').hitTestable(), findsOneWidget);
      // Cards, not a wide table: no sideways scroller for a finger to catch.
      expect(_sideways, findsNothing);

      // And a drag on a row brings the toolbar back.
      await t.drag(find.text('Person 19'), const Offset(0, 20000));
      await t.pumpAndSettle();
      expect(whole.pixels, 0);
      expect(find.text('20 rows').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    // The Statement and the quotation list at 390 x 664 hand their
    // table 47 and 39 px, the quotation list at 360 x 640 15 px. With
    // the rows pinned in a scroller of their own, one drag on the
    // search moved the table until the window showed nothing but rows,
    // and from there no drag brought the search back or reached the
    // pager. The Procurement Desk at 1366 x 650 gives its table 82 px:
    // under 120 px a laptop lays the rows out the same way.
    for (final (width, height, slot) in [
      (390.0, 664.0, 47.0),
      (390.0, 664.0, 39.0),
      (360.0, 640.0, 15.0),
      (360.0, 640.0, 120.0),
      (390.0, 664.0, 300.0),
      (1366.0, 650.0, 82.0),
      (1024.0, 600.0, 60.0),
    ]) {
      testWidgets('$width x $height, a $slot px slot: a drag anywhere moves '
          'the table, so the search and the pager stay in reach', (t) async {
        _window(t, width, height);
        await t.pumpWidget(
            phoneTable(rows: _people(30), height: slot, pageSize: 10));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(_downScrollers, findsOneWidget);
        final whole = _wholeTable(t);
        expect(whole.maxScrollExtent, greaterThan(0));
        const top = 24.0;
        final bottom = top + slot;

        // The first thing a thumb does: a drag up on the search.
        final search = t.getRect(find.byType(TextField));
        await t.dragFrom(
            Offset(search.center.dx,
                search.center.dy < bottom ? search.center.dy : bottom - 2),
            const Offset(0, -150));
        await t.pump();
        expect(whole.pixels, greaterThan(0));

        // From the middle of the table, every point of the slot moves
        // it, down and up: every 3 px, at three places across. Only
        // the sideways thumb's own 12 px strip is left out (a drag
        // there is the thumb's).
        final half = whole.maxScrollExtent / 2;
        for (var y = top + 1; y < bottom; y += 3) {
          for (final x in [40.0, width / 2, width - 40]) {
            for (final dy in [40.0, -40.0]) {
              whole.jumpTo(half);
              await t.pump();
              if (_sideways.evaluate().isNotEmpty) {
                final strip = t.getRect(_sideways);
                if (y > strip.bottom - 12 && y < strip.bottom) continue;
              }
              await t.dragFrom(Offset(x, y), Offset(0, dy));
              await t.pump();
              expect(whole.pixels, dy > 0 ? lessThan(half) : greaterThan(half),
                  reason: 'a drag ${dy > 0 ? 'down' : 'up'} at $x, $y');
            }
          }
        }

        // Down to the pager by drags in the middle, and it pages. (Its
        // buttons sit at the right end of the 1080 px body.)
        whole.jumpTo(0);
        if (_sideways.evaluate().isNotEmpty) {
          _sidewaysPosition(t).jumpTo(_sidewaysPosition(t).maxScrollExtent);
        }
        await t.pump();
        final middle = Offset(width / 2, top + slot / 2);
        for (var i = 0;
            i < 300 && find.byTooltip('Next page').hitTestable().evaluate().isEmpty;
            i++) {
          await t.dragFrom(middle, const Offset(0, -30));
          await t.pump();
        }
        await t.tap(find.byTooltip('Next page').hitTestable());
        await t.pumpAndSettle();
        expect(find.text('Showing 11–20 of 30'), findsOneWidget);

        // And back up to the search the same way.
        for (var i = 0; i < 300 && whole.pixels > 0; i++) {
          await t.dragFrom(middle, const Offset(0, 120));
          await t.pump();
        }
        expect(whole.pixels, 0);
        expect(t.getRect(find.byType(TextField)).top, top);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a table with few rows is no taller for it', (t) async {
      _window(t, 360, 640);
      await t.pumpWidget(phoneTable(rows: _people(1), height: 300));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      // One row: the card ends under it (and the thumb's strip), not
      // three rows down.
      final card = t.getRect(find.byType(AppTable<_Row>));
      expect(card.bottom - t.getRect(find.text('Person 0')).bottom,
          lessThan(30));
    });

    for (final height in [300.0, 150.0]) {
      testWidgets('in $height px its empty message stands whole and is '
          'reached by scrolling the table', (t) async {
        _window(t, 360, 640);
        await t.pumpWidget(phoneTable(rows: const [], height: height));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        final table = find.byWidgetPredicate((w) => w is AppTable);
        final title = find.text('Nothing here yet');
        final hint = find.text('They appear here as they are confirmed.');
        expect(t.getRect(table).bottom, lessThanOrEqualTo(24 + height));
        // The slot is too short to show it yet: the toolbar comes
        // first.
        expect(hint.hitTestable(), findsNothing);
        final whole = _wholeTable(t);
        expect(whole.maxScrollExtent, greaterThan(0));

        await t.drag(find.text('0 rows'), const Offset(0, -900));
        await t.pumpAndSettle();
        expect(whole.pixels, whole.maxScrollExtent);
        // The hint is the last line of the message: on the screen,
        // inside the slot, not cut.
        expect(hint.hitTestable(), findsOneWidget);
        expect(t.getRect(hint).bottom, lessThan(24 + height));
        expect(_cut(t, hint), isFalse);
        // The message has its whole height, icon to hint, in one
        // card: nothing of it scrolls separately.
        expect(
            find.descendant(
                of: table,
                matching: find.byWidgetPredicate((w) =>
                    w is Scrollable && w.axisDirection == AxisDirection.down)),
            findsOneWidget);
        expect(t.getRect(title).bottom, lessThan(t.getRect(hint).top));
        if (height >= 300) expect(title.hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('the Booking CRM on a phone', () {
    for (final (width, height) in [
      (320.0, 568.0),
      (360.0, 640.0),
      (390.0, 664.0),
      (390.0, 844.0),
    ]) {
      testWidgets('$width x $height: one scroller; drags on the rows reach '
          'the pager and bring the search back', (t) async {
        await _pumpBookingCrm(t, width, height, bookings: _bookings(64));
        expect(t.takeException(), isNull);
        await _openAllBookings(t);
        expect(t.takeException(), isNull);
        expect(find.text('64 rows'), findsOneWidget);

        final table = find.byWidgetPredicate((w) => w is AppTable);
        expect(_downScrollers, findsOneWidget);
        final whole = _wholeTable(t);
        expect(whole.maxScrollExtent, greaterThan(0));

        // A drag on the toolbar brings the rows up...
        await t.drag(find.text('64 rows'), const Offset(0, -200));
        await t.pumpAndSettle();
        // A cell of the first column, which is on screen whatever the
        // columns shown: the table remembers first sight of a column
        // across tests, so the later sizes open with every column and
        // the customer further right.
        final rows = find
            .descendant(
                of: table,
                matching: find.byWidgetPredicate((w) =>
                    w.key is ValueKey<String> &&
                    (w.key! as ValueKey<String>)
                        .value
                        .startsWith('phone-card-')))
            .hitTestable();
        expect(rows, findsWidgets);

        // ...and from there drags on the rows alone go on to the end,
        // where the pager is (its buttons at the right end of the wide
        // body).
        for (var i = 0; i < 400 && whole.pixels < whole.maxScrollExtent; i++) {
          // A card, wherever one is on screen; the pager when none is.
          final at = rows.evaluate().isNotEmpty
              ? t.getCenter(rows.first)
              : t.getCenter(_downScrollers);
          await t.dragFrom(at, const Offset(0, -150));
          await t.pump();
        }
        expect(whole.pixels, whole.maxScrollExtent);
        await t.tap(find.byTooltip('Next page').hitTestable());
        await t.pumpAndSettle();
        expect(find.text('Showing 51–64 of 64'), findsOneWidget);

        // And back to the search, by drags on the rows again.
        for (var i = 0; i < 400 && whole.pixels > 0; i++) {
          // A card, wherever one is on screen; the pager when none is.
          final at = rows.evaluate().isNotEmpty
              ? t.getCenter(rows.first)
              : t.getCenter(_downScrollers);
          await t.dragFrom(at, const Offset(0, 300));
          await t.pump();
        }
        expect(whole.pixels, 0);
        expect(find.descendant(of: table, matching: find.byType(TextField))
            .hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('360 x 640: "Nothing needs attention" reads in full',
        (t) async {
      await _pumpBookingCrm(t, 360, 640, bookings: _bookings(3));
      expect(t.takeException(), isNull);
      // With nothing needing attention the screen opens on All bookings;
      // the empty view is one tap away.
      expect(find.text('Nothing needs attention'), findsNothing);
      final tile = find.textContaining('Needs attention').first;
      await t.ensureVisible(tile);
      await t.tap(tile);
      await t.pumpAndSettle();
      final title = find.text('Nothing needs attention');
      expect(title, findsOneWidget);

      await t.drag(find.text('0 rows'), const Offset(0, -900));
      await t.pumpAndSettle();
      final hint = find.textContaining('No confirmed booking has');
      expect(title.hitTestable(), findsOneWidget);
      expect(hint.hitTestable(), findsOneWidget);
      expect(t.getRect(hint).bottom, lessThan(640 - 16));
      expect(_cut(t, hint), isFalse);
      expect(t.takeException(), isNull);
    });

  });

  group('from 600 px up, a table that fits its slot is laid out as it was',
      () {
    // Live's estimate: a row area of the slot less 190 px of chrome
    // (toolbar, gap, header band, pager, slack), never under 80 px.
    // A floor of three rows (132 px) here scrolled these tables as a
    // whole and cut the bottom of the card off (the Procurement Desk
    // at 1280 x 720), where the live table fitted.
    for (final (height, rowArea) in [
      (288.0, 80.0),
      (339.0, 101.0),
      (400.0, 162.0),
    ]) {
      testWidgets('1024 x $height: a $rowArea px row area, the pager in the '
          'slot, nothing scrolling as a whole', (t) async {
        _window(t, 1024, height);
        await t.pumpWidget(MaterialApp(
          theme: AppTheme.console,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AppTable<_Row>(
                      rows: _people(20),
                      columns: [
                        AppColumn(
                            id: 'name', label: 'Customer', text: (r) => r.name),
                        for (var i = 1; i < 3; i++)
                          AppColumn(
                              id: 'c$i',
                              label: 'Column $i',
                              text: (r) => '${r.id}-$i'),
                      ],
                      rowId: (r) => r.id,
                      pageSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(_sideways, findsNothing);
        expect(_wholeTable(t).maxScrollExtent, 0);

        final scrollers = find.descendant(
            of: find.byWidgetPredicate((w) => w is AppTable),
            matching: find.byWidgetPredicate((w) =>
                w is Scrollable && w.axisDirection == AxisDirection.down));
        expect(scrollers, findsNWidgets(2));
        // The second is the rows' own, between the header and pager.
        expect(t.getSize(scrollers.at(1)).height, closeTo(rowArea, 0.01));
        final next = find.byTooltip('Next page');
        expect(t.getRect(next).bottom, lessThanOrEqualTo(height - 24));
        expect(next.hitTestable(), findsOneWidget);
      });
    }

    // Wider than its box, in a slot the live table fitted with 7 px to
    // spare (the Procurement Desk at 1280 x 720 has half a pixel): the
    // thumb's 12 px strip comes out of the rows, and the table does
    // not scroll as a whole with the thumb below the slot.
    testWidgets('1024 px, a wide table with 7 px to spare: the strip '
        'takes its room from the rows, and all of it is in the slot',
        (t) async {
      _window(t, 1024, 800);
      await t.pumpWidget(_inSlot(
        AppTable<_Row>(
            rows: _people(20), columns: _wideColumns(), rowId: (r) => r.id),
        height: 160,
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(_wholeTable(t).maxScrollExtent, 0);
      expect(t.getRect(_sideways).bottom, lessThan(24 + 160 + 0.01));
      final rows = find
          .descendant(
              of: find.byWidgetPredicate((w) => w is AppTable),
              matching: find.byWidgetPredicate((w) =>
                  w is Scrollable && w.axisDirection == AxisDirection.down))
          .at(1);
      // Live: an 80 px row area and 7 px under the card. Now 75 and the
      // strip.
      expect(t.getSize(rows).height, closeTo(80 - (12 - 7), 1));
    });

    // Too short for the card (the live table drew over the bottom of
    // these slots): the card keeps 80 px of pinned rows and the table
    // scrolls as a whole, and wherever it has been scrolled to, at
    // least 40 px of the window is not rows, where a drag moves the
    // table.
    for (final slot in [120.0, 150.0, 180.0]) {
      testWidgets('1024 px, a $slot px slot: a band that is not rows is '
          'always in view, and a drag there moves the table', (t) async {
        _window(t, 1024, 800);
        await t.pumpWidget(_inSlot(
          AppTable<_Row>(
              rows: _people(30),
              columns: _wideColumns().take(3).toList(),
              rowId: (r) => r.id,
              pageSize: 10),
          height: slot,
        ));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final whole = _wholeTable(t);
        expect(whole.maxScrollExtent, greaterThan(0));
        final rowsBox = find
            .descendant(
                of: find.byWidgetPredicate((w) => w is AppTable),
                matching: find.byWidgetPredicate((w) =>
                    w is Scrollable && w.axisDirection == AxisDirection.down))
            .at(1);
        const top = 24.0;
        final bottom = top + slot;
        for (var offset = 0.0;; offset += 2) {
          final at = offset < whole.maxScrollExtent
              ? offset
              : whole.maxScrollExtent;
          whole.jumpTo(at);
          // Settled: a drag past an end stretches the content for a
          // few frames, and a stretched rectangle is not the layout.
          await t.pumpAndSettle();
          final rows = t.getRect(rowsBox);
          final shown = (rows.bottom < bottom ? rows.bottom : bottom) -
              (rows.top > top ? rows.top : top);
          expect(slot - shown, greaterThanOrEqualTo(40), reason: 'at $at');
          // A drag on the band moves the table, toward the other end.
          final above = rows.top - top >= bottom - rows.bottom;
          final y = above ? top + (rows.top - top) / 2 : (rows.bottom + bottom) / 2;
          final dy = at > 0 ? 30.0 : -30.0;
          await t.dragFrom(Offset(300, y), Offset(0, dy));
          await t.pump();
          expect(whole.pixels, isNot(at), reason: 'a drag at $y from $at');
          if (at == whole.maxScrollExtent) break;
        }
        expect(t.takeException(), isNull);
      });
    }
  });

  group('the table\'s phone toolbar', () {
    // Eight columns hidden from the start, as on the Leads list, so
    // the Columns control wears its longest everyday label. A key of
    // its own per test: a table hides its default columns once per key.
    List<AppColumn<_Row>> columns() => [
          AppColumn(id: 'name', label: 'Customer', text: (r) => r.name),
          for (var i = 1; i < 9; i++)
            AppColumn(
                id: 'h$i',
                label: 'Hidden $i',
                hiddenByDefault: true,
                text: (r) => '${r.id}-$i'),
        ];
    Widget table(String key, {required bool grid}) => _inPage(AppTable<_Row>(
          stateKey: key,
          rows: _people(4),
          columns: columns(),
          rowId: (r) => r.id,
          exportName: 'test',
          phoneToolbarGrid: grid,
        ));

    for (final width in [360.0, 390.0]) {
      testWidgets('$width px, asked for: search across, controls two to a '
          'row and 44 px high, the count under them', (t) async {
        _window(t, width, 800);
        await t.pumpWidget(table('grid-$width', grid: true));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final cell = (width - 2 * 24 - 8) / 2;

        final search = t.getRect(find.byType(TextField));
        expect(search.left, 24);
        expect(search.width, width - 2 * 24);
        expect(search.height, 44);

        final columns = t.getRect(find
            .ancestor(
                of: find.text('Columns · 8 hidden'),
                matching: find.byType(Container))
            .first);
        final export = t.getRect(find.byType(OutlinedButton));
        expect(columns.left, 24);
        expect(columns.top, search.bottom + 8);
        expect(columns.width, closeTo(cell, 0.01));
        expect(columns.height, 44);
        expect(export.right, width - 24);
        expect(export.top, columns.top);
        expect(export.width, closeTo(cell, 0.01));
        expect(export.height, 44);
        // Both say what they are, in full.
        expect(_cut(t, find.text('Columns · 8 hidden')), isFalse);
        expect(_cut(t, find.text('Export')), isFalse);
        expect(t.getRect(find.text('Export')).right,
            lessThan(export.right));
        expect(t.getRect(find.text('4 rows')).top,
            greaterThan(columns.bottom));

        // The cell still opens the column list.
        await t.tap(find.text('Columns · 8 hidden'));
        await t.pumpAndSettle();
        expect(find.text('Hidden 8'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('not asked for, a phone keeps the wrapping toolbar; asked '
        'for, 600 px keeps it too', (t) async {
      _window(t, 390, 800);
      await t.pumpWidget(table('wrap-390', grid: false));
      await t.pumpAndSettle();
      expect(find.byType(Chip), findsOneWidget);
      expect(t.getSize(find.byType(TextField)), const Size(260, 38));

      t.view.physicalSize = const Size(600, 800);
      await t.pumpWidget(table('wrap-600', grid: true));
      await t.pumpAndSettle();
      expect(find.byType(Chip), findsOneWidget);
      expect(t.getSize(find.byType(TextField)), const Size(260, 38));
      expect(t.takeException(), isNull);
    });
  });

  group('the Leads list on a phone', () {
    for (final (width, height) in [(390.0, 844.0), (360.0, 740.0)]) {
      testWidgets('$width px: nothing overflows, and the screen scrolls to '
          'the last lead', (t) async {
        await _pumpLeads(t, width, height);
        expect(t.takeException(), isNull);

        final page = find.byType(Scrollable).first;
        expect(t.widget<Scrollable>(page).axisDirection, AxisDirection.down);
        await t.scrollUntilVisible(find.text('Lead Number 5'), 120,
            scrollable: page);
        await t.pumpAndSettle();
        final last = t.getRect(find.text('Lead Number 5'));
        expect(last.top, greaterThanOrEqualTo(56));
        expect(last.bottom, lessThanOrEqualTo(height));
        expect(t.takeException(), isNull);
      });

      testWidgets('$width px: an empty list reads in full too', (t) async {
        await _pumpLeads(t, width, height, leads: const []);
        expect(t.takeException(), isNull);
        final title = find.text('No leads match the filters');
        await t.ensureVisible(title);
        await t.pumpAndSettle();
        expect(t.getRect(title).left, greaterThanOrEqualTo(16));
        expect(t.getRect(title).right, lessThanOrEqualTo(width - 16));
        expect(t.takeException(), isNull);
      });

      testWidgets('$width px: the filters sit two to a row at equal widths, '
          '44 px high, with no label cut', (t) async {
        await _pumpLeads(t, width, height);
        final cell = (width - 2 * 16 - 8) / 2;
        // Six filters and the Columns control: four rows, the last
        // with one cell.
        const rows = [
          ['Status: All', 'Employee: All'],
          ['Pipeline: All', 'Category: All'],
          ['Source: All', 'Campaign: All'],
          ['Payment: All', 'Type: All'],
        ];
        double? above;
        for (final pair in rows) {
          final left = t.getRect(_filterFrame(pair[0]));
          final right = t.getRect(_filterFrame(pair[1]));
          expect(left.left, 16);
          expect(right.right, width - 16);
          expect(left.width, closeTo(cell, 0.01));
          expect(right.width, closeTo(cell, 0.01));
          expect(left.top, right.top);
          expect(left.height, 44);
          expect(right.height, 44);
          if (above != null) expect(left.top, above + 44 + 8);
          above = left.top;
          for (final label in pair) {
            expect(_cut(t, find.text(label)), isFalse, reason: label);
            // In the middle of its 44 px, not against the top edge.
            expect(t.getRect(find.text(label)).center.dy,
                closeTo(left.center.dy, 1), reason: label);
          }
        }
        final columns = t.getRect(find
            .ancestor(of: _columnsLabel, matching: find.byType(Container))
            .first);
        expect(columns.left, 16);
        expect(columns.width, closeTo(cell, 0.01));
        expect(columns.height, 44);
        expect(columns.top, above! + 44 + 8);
        expect(_cut(t, _columnsLabel), isFalse);
        // The row count is the caption of the table, under the grid.
        expect(t.getRect(find.text('6 rows')).top,
            greaterThan(columns.bottom));

        // The search box runs the full width and is a thumb high.
        final search = t.getSize(find.byType(ToolbarSearch));
        expect(search.width, width - 2 * 16);
        expect(search.height, greaterThanOrEqualTo(44));
        expect(t.takeException(), isNull);
      });

      testWidgets('$width px: the longest option reads in full in the open '
          'list and shortens cleanly once chosen', (t) async {
        await _pumpLeads(t, width, height);
        const longest = 'Category: Transport';

        await t.ensureVisible(find.text('Category: All'));
        await t.pumpAndSettle();
        await t.tap(find.text('Category: All'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        // Every department is listed, whole, inside the screen.
        for (final label in kServiceCategories.values) {
          final option = find.text('Category: $label').hitTestable();
          expect(option, findsOneWidget, reason: label);
          expect(_cut(t, option), isFalse, reason: label);
          expect(t.getRect(option).left, greaterThanOrEqualTo(0));
          expect(t.getRect(option).right, lessThanOrEqualTo(width));
        }

        await t.tap(find.text(longest).hitTestable());
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        // Chosen: one line, ended with an ellipsis, inside its frame.
        final frame = t.getRect(_filterFrame(longest));
        final label = t.getRect(find.text(longest));
        expect(frame.width, closeTo((width - 2 * 16 - 8) / 2, 0.01));
        expect(frame.height, 44);
        expect(label.left, greaterThan(frame.left));
        expect(label.right, lessThan(frame.right));
        // And it filtered: the three transport leads are what is left.
        expect(find.text('3 rows'), findsOneWidget);
      });
    }

    testWidgets('typed search text survives a window dragged across the '
        'phone width', (t) async {
      await _pumpLeads(t, 390, 844);
      await t.enterText(find.byType(TextField).first, 'Number 4');
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(find.text('1 row'), findsOneWidget);

      t.view.physicalSize = const Size(900, 844);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      // The box still says what the list is filtered by.
      expect(find.widgetWithText(TextField, 'Number 4'), findsOneWidget);
      expect(find.text('1 row'), findsOneWidget);
    });
  });

  group('the Leads list from 600 px up is laid out as it was', () {
    for (final (width, height) in [
      (600.0, 900.0),
      (768.0, 1024.0),
      (820.0, 1180.0),
      (1024.0, 768.0),
      (1280.0, 800.0),
      (1440.0, 900.0),
    ]) {
      testWidgets('$width px', (t) async {
        await _pumpLeads(t, width, height);
        expect(t.takeException(), isNull);

        // The header is pinned and the table fills what is left: the
        // table sits in an Expanded, not in a page that scrolls.
        final table = find.byWidgetPredicate((w) => w is AppTable<Lead>);
        expect(table, findsOneWidget);
        expect(t.widget<AppTable<Lead>>(table).stickyHeader, isTrue);
        expect(
            find.ancestor(of: table, matching: find.byType(Expanded)).first,
            findsOneWidget);
        final expanded = t.widget<Expanded>(find
            .ancestor(of: table, matching: find.byType(Expanded))
            .first);
        expect(expanded.child, isA<AppTable<Lead>>());
        expect(t.getRect(table).bottom, lessThanOrEqualTo(height - 16));
        // And it is pinned there: only its rows scroll.
        expect(_wholeTable(t).maxScrollExtent, 0);

        // The filters are the FilterDropdowns they were, at their own
        // widths and heights, and the search box is 230 px.
        expect(find.byWidgetPredicate((w) => w is FilterDropdown),
            findsNWidgets(8));
        final status = t.getSize(
            find.byWidgetPredicate((w) => w is FilterDropdown<LeadStatus?>));
        final type = t.getSize(
            find.byWidgetPredicate((w) => w is FilterDropdown<LeadKind?>));
        expect(status.height, lessThan(30));
        expect(status.width, isNot(type.width));
        expect(t.getSize(find.byType(ToolbarSearch)).width, 230);
        // The Columns control is the chip, and the count leads.
        expect(find.ancestor(of: _columnsLabel, matching: find.byType(Chip)),
            findsOneWidget);
        expect(t.getRect(find.text('6 rows')).left, 16);
      });
    }
  });
}
