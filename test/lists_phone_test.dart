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
//  - a table in a slot too short for it (a phone, where the toolbar
//    wraps) shrinks its row area instead of drawing over the bottom,
//    but never under three rows: in a slot too short even for that
//    (a short phone) it keeps them and scrolls as a whole, on the
//    shared table and on the real Booking CRM at 360 x 640; an empty
//    message stands whole and is reached the same way;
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
ScrollPosition _wholeTable(WidgetTester t) => t
    .state<ScrollableState>(find
        .descendant(
            of: find.byWidgetPredicate((w) => w is AppTable),
            matching: find.byType(Scrollable))
        .first)
    .position;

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
      // With rows the header scrolls sideways with its columns.
      expect(_sideways, findsOneWidget);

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
      expect(_sideways, findsOneWidget);
    });
  });

  group('a table in a slot too short for it', () {
    // A phone: a toolbar that wraps to several lines, in a slot the
    // screen pinned its header above.
    Widget phoneTable({required List<_Row> rows, required double height}) =>
        _inSlot(
          AppTable<_Row>(
            rows: rows,
            columns: _wideColumns(),
            rowId: (r) => r.id,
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

    testWidgets('shrinks its rows instead of drawing over the bottom',
        (t) async {
      _window(t, 390, 844);
      await t.pumpWidget(phoneTable(rows: _people(20), height: 460));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(t.getRect(_sideways).bottom, lessThanOrEqualTo(24 + 460));
      // It fits, so the table has nowhere to scroll as a whole, and
      // the first rows are there to be pressed.
      expect(_wholeTable(t).maxScrollExtent, 0);
      for (final name in ['Person 0', 'Person 1', 'Person 2']) {
        expect(find.text(name).hitTestable(), findsOneWidget, reason: name);
      }

      // The rows that do not fit are reached by scrolling them.
      await t.drag(find.text('Person 0'), const Offset(0, -2000));
      await t.pumpAndSettle();
      expect(find.text('Person 19').hitTestable(), findsOneWidget);
      expect(_wholeTable(t).pixels, 0);
      expect(t.takeException(), isNull);
    });

    // A short phone: the toolbar alone nearly fills the slot. The
    // rows used to shrink into what was left, down to nothing.
    for (final height in [300.0, 240.0, 120.0]) {
      testWidgets('in $height px it keeps three rows and scrolls as a '
          'whole, inside the slot', (t) async {
        _window(t, 360, 640);
        await t.pumpWidget(phoneTable(rows: _people(20), height: height));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        final table = find.byWidgetPredicate((w) => w is AppTable);
        // The table is no taller than its slot; what does not fit is
        // scrolled to, not drawn over the screen below.
        expect(t.getRect(table).bottom, lessThanOrEqualTo(24 + height));
        final whole = _wholeTable(t);
        expect(whole.axis, Axis.vertical);
        expect(whole.maxScrollExtent, greaterThan(0));
        expect(find.text('20 rows').hitTestable(), findsOneWidget);

        // A thumb on the toolbar brings the rows up.
        await t.drag(find.text('20 rows'), const Offset(0, -900));
        await t.pumpAndSettle();
        expect(whole.pixels, whole.maxScrollExtent);
        // Three rows have their full height in the card, with the
        // strip of the sideways thumb under them.
        final third = t.getRect(find.text('Person 2'));
        final strip = t.getRect(_sideways).bottom - 12;
        expect(third.bottom, lessThan(strip));
        expect(strip - t.getRect(find.text('Customer')).bottom,
            greaterThanOrEqualTo(3 * 38));
        if (height >= 240) {
          // And where the slot can show them, they can be pressed.
          for (final name in ['Customer', 'Person 0', 'Person 1', 'Person 2']) {
            expect(find.text(name).hitTestable(), findsOneWidget,
                reason: name);
          }
        }

        // The rest are reached by scrolling the rows, as ever.
        await t.drag(find.text('Person 2'), const Offset(0, -2000));
        await t.pumpAndSettle();
        expect(find.text('Person 19').hitTestable(), findsOneWidget);
        expect(t.getRect(table).bottom, lessThanOrEqualTo(24 + height));

        // And the toolbar comes back: by the strip under the rows, at
        // the end the thumb is not on (the rows scroll themselves).
        final under = t.getRect(_sideways);
        await t.dragFrom(
            Offset(under.right - 40, under.bottom - 6), const Offset(0, 900));
        await t.pumpAndSettle();
        expect(whole.pixels, 0);
        expect(find.text('20 rows').hitTestable(), findsOneWidget);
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
      final card = t.getRect(_sideways);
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

  group('the Booking CRM on a short phone', () {
    for (final (width, height) in [(360.0, 640.0), (390.0, 664.0)]) {
      testWidgets('$width x $height: the rows are there under the toolbar, '
          'three at a time', (t) async {
        await _pumpBookingCrm(t, width, height, bookings: _bookings(12));
        expect(t.takeException(), isNull);
        await _openAllBookings(t);
        expect(t.takeException(), isNull);
        expect(find.text('12 rows'), findsOneWidget);

        final table = find.byWidgetPredicate((w) => w is AppTable);
        expect(t.getRect(table).bottom, lessThanOrEqualTo(height - 24));
        final whole = _wholeTable(t);
        expect(whole.maxScrollExtent, greaterThan(0));

        await t.drag(find.text('12 rows'), const Offset(0, -900));
        await t.pumpAndSettle();
        expect(whole.pixels, whole.maxScrollExtent);
        final rows = find.textContaining('Traveller ').hitTestable();
        expect(rows.evaluate().length, greaterThanOrEqualTo(3));
        expect(t.getRect(_sideways).bottom, lessThanOrEqualTo(height - 24));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('360 x 640: "Nothing needs attention" reads in full',
        (t) async {
      await _pumpBookingCrm(t, 360, 640, bookings: _bookings(3));
      expect(t.takeException(), isNull);
      final title = find.text('Nothing needs attention');
      expect(title, findsOneWidget);

      await t.drag(find.text('0 rows'), const Offset(0, -900));
      await t.pumpAndSettle();
      final hint = find.textContaining('No confirmed booking has');
      expect(title.hitTestable(), findsOneWidget);
      expect(hint.hitTestable(), findsOneWidget);
      expect(t.getRect(hint).bottom, lessThan(640 - 24));
      expect(_cut(t, hint), isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('390 x 844: there is room, so nothing about it moved',
        (t) async {
      await _pumpBookingCrm(t, 390, 844, bookings: _bookings(12));
      await _openAllBookings(t);
      expect(t.takeException(), isNull);
      // Pinned in its slot: the table does not scroll as a whole, and
      // rows are on the screen without touching anything.
      expect(_wholeTable(t).maxScrollExtent, 0);
      expect(find.textContaining('Traveller ').hitTestable().evaluate().length,
          greaterThanOrEqualTo(3));
      expect(t.getRect(_sideways).bottom, lessThanOrEqualTo(844 - 24));
    });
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
        expect(t.getRect(title).left, greaterThanOrEqualTo(24));
        expect(t.getRect(title).right, lessThanOrEqualTo(width - 24));
        expect(t.takeException(), isNull);
      });

      testWidgets('$width px: the filters sit two to a row at equal widths, '
          '44 px high, with no label cut', (t) async {
        await _pumpLeads(t, width, height);
        final cell = (width - 2 * 24 - 8) / 2;
        // Six filters and the Columns control: four rows, the last
        // with one cell.
        const rows = [
          ['Status: All', 'Dept: All'],
          ['Source: All', 'Campaign: All'],
          ['Payment: All', 'Type: All'],
        ];
        double? above;
        for (final pair in rows) {
          final left = t.getRect(_filterFrame(pair[0]));
          final right = t.getRect(_filterFrame(pair[1]));
          expect(left.left, 24);
          expect(right.right, width - 24);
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
        expect(columns.left, 24);
        expect(columns.width, closeTo(cell, 0.01));
        expect(columns.height, 44);
        expect(columns.top, above! + 44 + 8);
        expect(_cut(t, _columnsLabel), isFalse);
        // The row count is the caption of the table, under the grid.
        expect(t.getRect(find.text('6 rows')).top,
            greaterThan(columns.bottom));

        // The search box runs the full width and is a thumb high.
        final search = t.getSize(find.byType(ToolbarSearch));
        expect(search.width, width - 2 * 24);
        expect(search.height, greaterThanOrEqualTo(44));
        expect(t.takeException(), isNull);
      });

      testWidgets('$width px: the longest option reads in full in the open '
          'list and shortens cleanly once chosen', (t) async {
        await _pumpLeads(t, width, height);
        const longest = 'Dept: Transport Department';

        await t.ensureVisible(find.text('Dept: All'));
        await t.pumpAndSettle();
        await t.tap(find.text('Dept: All'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        // Every department is listed, whole, inside the screen.
        for (final d in Department.values) {
          if (d == Department.superAdmin) continue;
          final option = find.text('Dept: ${d.label}').hitTestable();
          expect(option, findsOneWidget, reason: d.label);
          expect(_cut(t, option), isFalse, reason: d.label);
          expect(t.getRect(option).left, greaterThanOrEqualTo(0));
          expect(t.getRect(option).right, lessThanOrEqualTo(width));
        }

        await t.tap(find.text(longest).hitTestable());
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        // Chosen: one line, ended with an ellipsis, inside its frame.
        final frame = t.getRect(_filterFrame(longest));
        final label = t.getRect(find.text(longest));
        expect(frame.width, closeTo((width - 2 * 24 - 8) / 2, 0.01));
        expect(frame.height, 44);
        expect(label.left, greaterThan(frame.left));
        expect(label.right, lessThan(frame.right));
        expect(_cut(t, find.text(longest)), isTrue);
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
        expect(t.getRect(table).bottom, lessThanOrEqualTo(height - 24));
        // And it is pinned there: only its rows scroll.
        expect(_wholeTable(t).maxScrollExtent, 0);

        // The filters are the FilterDropdowns they were, at their own
        // widths and heights, and the search box is 230 px.
        expect(find.byWidgetPredicate((w) => w is FilterDropdown),
            findsNWidgets(6));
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
        expect(t.getRect(find.text('6 rows')).left, 24);
      });
    }
  });
}
