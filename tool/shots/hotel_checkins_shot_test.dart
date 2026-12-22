import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/hotel_stays_repair_card.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/stay_list_logic.dart';
import 'package:mavensfly/features/admin/ops/stay_reads.dart';

import '../../test/support/ops_sample_days.dart';

/// Pictures of Hotel check-ins for the owner (made-up data only). Run:
///   `OUT=dir flutter test --no-pub tool/shots/hotel_checkins_shot_test.dart`
/// `NIGHT=1` draws them in night mode, with `-night` in their names.
///
/// 1280 and 1440 are the widths of the WINDOW: the side menu takes 248 of
/// them, so the page is drawn 1,032 and 1,192 px wide.
///
/// `board-before` is the first picture of this file drawn in a copy of
/// acca2ccd, the branch point, with today's `ops_sample_days.dart` beside
/// it: the same made-up day. The List, the Calendar, the history and the
/// repair card are not there, so in that copy this file keeps only the
/// Board.
final _out = Platform.environment['OUT'] ?? 'build/shots';
final _night = (Platform.environment['NIGHT'] ?? '').isNotEmpty;

const _menu = 248.0;

Future<void> _fonts() async {
  const weights = {
    'Regular': 400,
    'Medium': 500,
    'SemiBold': 600,
    'Bold': 700,
    'ExtraBold': 800,
  };
  for (final e in weights.entries) {
    final bytes =
        File('assets/google_fonts/Inter-${e.key}.ttf').readAsBytesSync();
    for (final name in [
      'Inter_${e.value}',
      'Inter',
      if (e.value == 400) 'Roboto',
    ]) {
      final l = FontLoader(name)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
    }
  }
  final icons = File(
      '/root/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  final l = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
  await l.load();
}

// ── Made-up data ────────────────────────────────────────────────────────

/// The Hotels desk, who may also see invoices.
const _desk = StaffMember(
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

const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'Owner',
    department: Department.superAdmin);

/// The history of the stay with many names: what came from its invoice and
/// what the desk typed on the booking.
const _history = <Map<String, dynamic>>[
  {
    'what': 'Booking created',
    'detail': 'From invoice MF-INV-270104-100033',
    'by': 'sana.khalid@example.test',
    'at': '2027-01-04T07:12:00.000Z',
    'componentIds': ['inv1'],
  },
  {
    'what': 'Hotel stay changed from invoice MF-INV-270104-100033',
    'detail': '',
    'by': 'sana.khalid@example.test',
    'at': '2027-01-07T06:05:00.000Z',
    'componentIds': ['inv1'],
    'changes': [
      {
        'componentId': 'inv1',
        'field': 'checkOut',
        'from': '2027-01-15',
        'to': '2027-01-18',
      },
      {
        'componentId': 'inv1',
        'field': 'travellers',
        'from': 'Muhammad Abdullah Khan Sample\nZainab Fatima Sample',
        'to': 'Muhammad Abdullah Khan Sample\nZainab Fatima Sample\n'
            'Hamza Sample\nAyesha Sample\nIbrahim Sample',
      },
    ],
  },
  {
    'what': 'Updated Hotel',
    'detail': 'HCN-90210',
    'by': 'omar.farooq@example.test',
    'at': '2027-01-08T10:41:00.000Z',
    'componentIds': ['inv1'],
    'changes': [
      {'componentId': 'inv1', 'field': 'hcn', 'from': '', 'to': 'HCN-90210'},
    ],
  },
  {
    'what': 'Invoice MF-INV-270104-100033 says something else',
    'detail': 'Check-out 20 Jan 2027 · Rooms 3',
    'by': 'automatic check',
    'at': '2027-01-10T08:55:00.000Z',
    'componentIds': ['inv1'],
  },
];

const _manyNames = 'MF-BKG-270104-100033#inv1';

StayRepairPlan _plan() {
  Map<String, dynamic> row(int n, String name, String hotel, String from,
          String to, String what) =>
      {
        'invoice': 'MF-INV-2609${10 + n}-1000${10 + n}',
        'booking': 'MF-BKG-2609${10 + n}-1000${10 + n}',
        'name': name,
        'hotel': hotel,
        'checkIn': from,
        'checkOut': to,
        'what': what,
      };
  return StayRepairPlan.fromMap({
    'read': {'invoices': 612, 'bookings': 540},
    'show': {
      'count': 41,
      'rows': [
        row(1, 'Adeel Sample', 'Sample Towers', '2027-01-10', '2027-01-15',
            'new on the board'),
        row(2, 'Second Sample Travel and Tours', 'Sample Garden',
            '2027-01-28', '2027-02-02', 'gets its dates'),
        row(3, 'Bilal Sample', 'Sample Garden', '2027-01-14', '2027-01-19',
            'gets its guest names and confirmation number'),
      ],
    },
    'cancel': {
      'count': 7,
      'rows': [
        row(4, 'Hina Sample', 'Sample Towers', '2027-01-12', '2027-01-16',
            'taken off the invoice'),
      ],
    },
    'flag': {
      'count': 3,
      'rows': [
        row(5, 'Omar Sample', 'Sample Towers', '2027-01-06', '2027-01-12',
            'the invoice says check-out 14 Jan 2027'),
      ],
    },
    'left': {
      'count': 18,
      'rows': [
        {
          'invoice': 'MF-INV-260811-100022',
          'booking': '',
          'name': 'Sana Sample',
          'why': 'August test number',
        },
      ],
    },
    'bookings': 212,
    'made': 4,
    'unmarked': 9,
    'todo': [for (var i = 0; i < 212; i++) 'MF-INV-$i'],
  });
}

// ── Camera ──────────────────────────────────────────────────────────────

final _frame = GlobalKey();

Future<ProviderContainer> _open(WidgetTester t, double window, double height,
    Widget page, {StaffMember me = _desk}) async {
  final size = Size(window > 600 ? window - _menu : window, height);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  setConsoleBrightness(_night);
  addTearDown(() => setConsoleBrightness(false));
  final bookings = sampleInvoiceDay();
  await t.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
      opsRangeBookingsProvider.overrideWith(
          (ref, key) => Stream.value(OpsRangeResult(bookings))),
      opsClockProvider.overrideWithValue(() => kInvoiceNow),
      stayReaderProvider.overrideWithValue((
        timeline: (number, lineId) async =>
            '$number#$lineId' == _manyNames ? _history : const [],
        invoice: (doc) async => const {'status': 'partial'},
      )),
      stayRepairApiProvider.overrideWithValue((
        check: () async => _plan(),
        apply: (numbers) async =>
            (changed: numbers.length, failed: 0, stopped: false),
      )),
    ],
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(backgroundColor: cc.paper, body: page),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pumpAndSettle();
  return ProviderScope.containerOf(t.element(find.byType(Scaffold).first));
}

Future<void> _shoot(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  final b = _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name${_night ? '-night' : ''}.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<ProviderContainer> _screen(
    WidgetTester t, double window, double height) =>
    _open(t, window, height, const HotelCheckinsSection());

Future<void> _list(
    WidgetTester t, ProviderContainer c, StayQuery query) async {
  c.read(hotelListQueryProvider.notifier).show(query);
  c.read(hotelViewProvider.notifier).show(HotelView.list);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  for (final (window, tall) in [(1280.0, 1150.0), (390.0, 1900.0)]) {
    final at = '${window.toInt()}';

    testWidgets('the Board, $at', (t) async {
      await _screen(t, window, tall);
      await _shoot(t, 'board-after-$at');
    });

    testWidgets('the List, Upcoming check-ins, $at', (t) async {
      final c = await _screen(t, window, tall);
      await _list(t, c, const StayQuery());
      await _shoot(t, 'list-upcoming-$at');
    });

    testWidgets('the List, what does not match its invoice, $at', (t) async {
      final c = await _screen(t, window, tall);
      await _list(t, c, const StayQuery(view: StayListView.mismatch));
      await _shoot(t, 'list-mismatch-$at');
    });

    testWidgets('the Calendar, $at', (t) async {
      final c = await _screen(t, window, window > 600 ? 1050 : 1000);
      c.read(hotelViewProvider.notifier).show(HotelView.calendar);
      await _shoot(t, 'calendar-$at');
    });

    testWidgets('a stay, its facts and its history, $at', (t) async {
      await _screen(t, window, window > 600 ? 860 : 844);
      final row = find.byKey(const ValueKey(_manyNames));
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(find
          .descendant(
              of: row, matching: find.text('Muhammad Abdullah Khan Sample'))
          .first);
      await _shoot(t, 'stay-open-$at');
      await t.ensureVisible(find.textContaining('Booking created'));
      await _shoot(t, 'stay-history-$at');
    });

    testWidgets('the repair of older bookings, $at', (t) async {
      await _open(
          t,
          window,
          window > 600 ? 900 : 1250,
          const SingleChildScrollView(
              padding: EdgeInsets.all(16), child: HotelStaysRepairCard()),
          me: _ceo);
      await t.tap(find.byKey(const ValueKey('hotel-stays-check')));
      await _shoot(t, 'repair-plan-$at');
      await t.tap(find.byKey(const ValueKey('hotel-stays-apply')));
      await _shoot(t, 'repair-done-$at');
    });
  }

  testWidgets('the List as a table, 1440', (t) async {
    final c = await _screen(t, 1440, 1150);
    await _list(t, c, const StayQuery(view: StayListView.all));
    await _shoot(t, 'list-table-1440');
  });

  testWidgets('the filters on a phone, 390', (t) async {
    final c = await _screen(t, 390, 844);
    await _list(t, c, const StayQuery(agent: 'Sample Agency'));
    await t.ensureVisible(find.byKey(const ValueKey('stays-filter-more')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('stays-filter-more')));
    await _shoot(t, 'list-filters-390');
  });
}
