import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/hotel_stays_repair_card.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/stay_list_logic.dart';
import 'package:mavensfly/features/admin/ops/stay_reads.dart';

import '../../test/support/ops_sample_days.dart';
import 'hotel_checkins_camera.dart';

/// Pictures of Hotel check-ins for the owner (made-up data only). Run:
///   `OUT=dir flutter test --no-pub tool/shots/hotel_checkins_shot_test.dart`
/// `NIGHT=1` draws them in night mode, with `-night` in their names.
///
/// The Board before and after has a file of its own,
/// hotel_checkins_board_shot_test.dart.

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
            'gets its dates'),
        row(2, 'Second Sample Travel and Tours', 'Sample Garden',
            '2027-01-28', '2027-02-02', 'new on the board'),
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

Future<ProviderContainer> _open(
    WidgetTester t, double window, double height, Widget page,
    {StaffMember me = _desk}) async {
  final bookings = sampleInvoiceDay();
  await openShot(
    t,
    window,
    height,
    page,
    (app) => ProviderScope(
      retry: (_, _) => null,
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
        confirmedBookingsProvider
            .overrideWith((ref) => Stream.value(bookings)),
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
      child: app,
    ),
  );
  return ProviderScope.containerOf(t.element(find.byType(Scaffold).first));
}

Future<ProviderContainer> _screen(WidgetTester t, double window) =>
    _open(t, window, 844, const HotelCheckinsSection());

Future<void> _list(
    WidgetTester t, ProviderContainer c, StayQuery query) async {
  c.read(hotelListQueryProvider.notifier).show(query);
  c.read(hotelViewProvider.notifier).show(HotelView.list);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(loadShotFonts);

  for (final window in [1280.0, 390.0]) {
    final at = '${window.toInt()}';

    testWidgets('the List, Upcoming check-ins, $at', (t) async {
      final c = await _screen(t, window);
      await _list(t, c, const StayQuery());
      await fitPage(t);
      await shoot(t, 'list-upcoming-$at');
    });

    testWidgets('the List, what does not match its invoice, $at', (t) async {
      final c = await _screen(t, window);
      await _list(t, c, const StayQuery(view: StayListView.mismatch));
      await fitPage(t);
      await shoot(t, 'list-mismatch-$at');
    });

    testWidgets('the Calendar, $at', (t) async {
      final c = await _screen(t, window);
      c.read(hotelViewProvider.notifier).show(HotelView.calendar);
      await t.pumpAndSettle();
      await fitPage(t);
      await shoot(t, 'calendar-$at');
    });

    testWidgets('a stay, its facts and its history, $at', (t) async {
      await _screen(t, window);
      final row = find.byKey(const ValueKey(_manyNames));
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(find
          .descendant(
              of: row, matching: find.text('Muhammad Abdullah Khan Sample'))
          .first);
      await t.pumpAndSettle();
      await fitDialog(t);
      await shoot(t, 'stay-open-$at');
      await fitDialogFrom(t, find.text('HISTORY'));
      await shoot(t, 'stay-history-$at');
    });

    testWidgets('the repair of older bookings, $at', (t) async {
      await _open(
          t,
          window,
          844,
          const SingleChildScrollView(
              padding: EdgeInsets.all(16), child: HotelStaysRepairCard()),
          me: _ceo);
      await t.tap(find.byKey(const ValueKey('hotel-stays-check')));
      await t.pumpAndSettle();
      await fitPage(t);
      await shoot(t, 'repair-plan-$at');
      await t.tap(find.byKey(const ValueKey('hotel-stays-apply')));
      await t.pumpAndSettle();
      await fitPage(t);
      await shoot(t, 'repair-done-$at');
    });
  }

  testWidgets('the List as a table, 1440', (t) async {
    final c = await _screen(t, 1440);
    await _list(t, c, const StayQuery(view: StayListView.all));
    await fitPage(t);
    await shoot(t, 'list-table-1440');
  });

  testWidgets('the filters on a phone, 390', (t) async {
    final c = await _screen(t, 390);
    await _list(t, c, const StayQuery(agent: 'Sample Agency'));
    await t.ensureVisible(find.byKey(const ValueKey('stays-filter-more')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('stays-filter-more')));
    await shoot(t, 'list-filters-390');
  });
}
