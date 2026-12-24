// Transport dispatch shows what was sold (owner, 23 Dec 2026: "many
// transport details were entered, and Transport dispatch shows none").
//
// The board is pumped whole over the bookings the server makes of an
// invoice: one sentence for each line, no day in the boxes of the booking
// form. The worked example is an agent's sale for six pilgrims:
//
//   Jeddah Airport › Makkah hotel · HiAce · 10 Jan 2027 · 6 persons
//   Makkah › Madinah · HiAce · 15 Jan 2027 · 6 persons
//   Madinah › Madinah Airport · GMC, and nobody wrote its day
//
// The first two stand on their days, in all three views. The third is not
// lost: it stands above the board, and a press gives it its day.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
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
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';
import 'package:mavensfly/features/admin/ops/transport_dispatch.dart';
import 'package:mavensfly/features/admin/ops/transport_undated.dart';
import 'package:mavensfly/features/admin/ops/trip_logic.dart';

import 'support/fake_ops_writer.dart';
import 'support/ops_sample_days.dart';

const _first =
    'Transport · Jeddah Airport › Makkah hotel · HiAce · 10 Jan 2027 '
    '· 6 persons';
const _second =
    'Transport · Makkah › Madinah · HiAce · 15 Jan 2027 · 6 persons';
const _third = 'Transport · Madinah › Madinah Airport · GMC';

/// 08:00 UTC on Sunday 10 January 2027: 11:00 in Makkah.
final _now = DateTime.utc(2027, 1, 10, 8);
const _day = OpsDay(2027, 1, 10);

/// The booking the server made of an invoice until now: for each line its
/// words and its quantity, and nothing else.
ConfirmedBooking _ofInvoice(
  List<(String, int)> lines, {
  String number = '270102-0012',
  bool agent = true,
  String kind = 'transport',
  DateTime? sold,
}) => ConfirmedBooking.fromMap('MF-BKG-$number', {
  'number': 'MF-BKG-$number',
  'stage': 'confirmed',
  'customerName': agent ? 'Al Noor Travels' : 'Adeel Sample',
  'partyType': agent ? 'b2b' : 'b2c',
  'dept': 'umrah',
  'invoiceNumber': 'MF-INV-$number',
  'fromInvoice': true,
  'createdAt': (sold ?? DateTime.utc(2027, 1, 2, 7)).toIso8601String(),
  'updatedAt': (sold ?? DateTime.utc(2027, 1, 2, 7)).toIso8601String(),
  'components': [
    for (final (i, (title, qty)) in lines.indexed)
      {
        'id': 'inv${i + 1}',
        'kind': kind,
        'status': 'draft',
        'pax': qty,
        'sellPkr': 22000,
        'deadlines': const [],
        'fields': {'title': title},
      },
  ],
});

final _sale = _ofInvoice([(_first, 1), (_second, 1), (_third, 1)]);

/// Everything on screen, icons left out.
List<String> _texts() => [
  for (final e in find.byType(RichText).evaluate())
    (e.widget as RichText).text.toPlainText(includePlaceholders: false).trim(),
].where((s) => s.isNotEmpty).toList();

String _screen() => _texts().join('\n');

/// The board over [bookings]; what the fill-in window saves goes to
/// [saved], and stands on the board at once, as it does after a save.
Future<FakeOpsWriter> _pump(
  WidgetTester t,
  List<ConfirmedBooking> bookings, {
  double width = 1192,
  StaffMember me = opsSystemAdmin,
  List<BookingComponent>? saved,
  Object? refuse,
  Set<String> cancelled = const {},
}) async {
  t.view.physicalSize = Size(width, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final fake = FakeOpsWriter(bookings, clock: () => _now);
  await t.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
        confirmedBookingsProvider.overrideWith((ref) => fake.bookings),
        opsRangeBookingsProvider.overrideWith(
          (ref, key) => Stream.value(const OpsRangeResult([])),
        ),
        transportDriversProvider.overrideWith((ref) => fake.savedDrivers),
        opsClockProvider.overrideWithValue(() => _now),
        opsWriterProvider.overrideWithValue(fake),
        cancelledInvoicesProvider.overrideWithValue(cancelled),
        serviceSaverProvider.overrideWithValue((booking, line) async {
          if (refuse != null) throw refuse;
          saved?.add(line);
          fake.replaceLine(booking.number, line);
        }),
      ],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: const Scaffold(body: TransportDispatchSection()),
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 100));
  return fake;
}

Finder _card(String id) => find.byKey(ValueKey('trip-card-$id'));
Finder _in(Finder of, String text) =>
    find.descendant(of: of, matching: find.textContaining(text));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pumpAndSettle();
}

/// Chooses [day] of the open month in a date picker.
Future<void> _choose(WidgetTester t, String day) async {
  await t.tap(find.text(day).last);
  await t.pump();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

void main() {
  const one = 'MF-BKG-270102-0012#inv1';
  const two = 'MF-BKG-270102-0012#inv2';
  const three = 'MF-BKG-270102-0012#inv3';

  testWidgets('the example: today’s transfer with everything the invoice says, '
      'and no money', (t) async {
    await _pump(t, [_sale]);
    expect(_card(one), findsOneWidget);
    expect(_card(two), findsNothing, reason: 'it drives on 15 January');
    for (final words in [
      'Jeddah Airport › Makkah hotel',
      'HiAce',
      'Al Noor Travels',
      '6 passengers',
      'Agent: Al Noor Travels',
      'MF-BKG-270102-0012',
      'MF-INV-270102-0012',
      'Time not set',
      'No driver assigned',
    ]) {
      expect(_in(_card(one), words), findsWidgets, reason: words);
    }
    expect(_screen(), isNot(matches(RegExp(r'PKR|SAR|Rs\b|22,?000'))));
    expect(_screen(), isNot(contains('COMPANY: DRAFT')));
    expect(_screen(), isNot(contains('No transfers on this day')));
  });

  testWidgets('the next days are a press away, and the transfer of 15 January '
      'stands there in all three views', (t) async {
    await _pump(t, [_sale]);
    expect(find.text('Next days with transfers'), findsOneWidget);
    await _tap(t, find.text('Fri 15 Jan · 1'));
    expect(_card(two), findsOneWidget);
    expect(_in(_card(two), 'Makkah › Madinah'), findsWidgets);
    expect(_in(_card(two), 'No flight'), findsOneWidget);
    expect(_screen(), isNot(contains('Hotel to hotel')), reason: 'a guess');
    expect(find.text('Sun 10 Jan · 1'), findsOneWidget, reason: 'and back');
    await _tap(t, find.text('List'));
    expect(find.text('Makkah › Madinah'), findsOneWidget);
    expect(find.text('Agent: Al Noor Travels'), findsWidgets);
    expect(find.text('MF-INV-270102-0012'), findsOneWidget);
    await _tap(t, find.text('Calendar'));
    expect(_screen(), contains('Al Noor Travels'));
    expect(t.takeException(), isNull);
  });

  testWidgets('the transfer without a day stands above the board; its day '
      'puts it on the board', (t) async {
    final saved = <BookingComponent>[];
    await _pump(t, [_sale], saved: saved);
    expect(find.text('Transfers without a day'), findsOneWidget);
    final row = find.byKey(const ValueKey('undated-$three'));
    expect(row, findsOneWidget);
    expect(_in(row, 'Madinah › Madinah Airport'), findsOneWidget);
    expect(_in(row, 'GMC · Agent: Al Noor Travels'), findsOneWidget);
    expect(_in(row, 'Day not entered'), findsOneWidget);
    expect(
      t.getTopLeft(row).dy,
      lessThan(t.getTopLeft(_card(one)).dy),
      reason: 'above the board',
    );

    await _tap(t, find.text('Enter the day'));
    expect(find.text('On the invoice: $_third'), findsOneWidget);
    await _tap(t, find.text('Save'));
    expect(find.text('Choose the day first.'), findsOneWidget);
    await _tap(t, find.text('Day of the pick-up'));
    await _choose(t, '10');
    await t.enterText(find.widgetWithText(TextField, 'Passengers'), '6');
    await _tap(t, find.text('Save'));

    final line = saved.single;
    expect(line.startAt, DateTime.utc(2027, 1, 9, 19), reason: 'Lahore');
    expect(line.fields, {
      'title': _third,
      'route': 'Madinah › Madinah Airport',
      'vehicle': 'GMC',
      'pax': '6',
      'serviceDate': '2027-01-10',
    });
    expect(find.text('Transfers without a day'), findsNothing);
    expect(_card(three), findsOneWidget);
    expect(find.text('Saved. The transfer is on Sun 10 Jan.'), findsOneWidget);
  });

  testWidgets('on a phone both windows fit, and a booking number is whole', (
    t,
  ) async {
    const number = 'MF-BKG-270102-0012';
    for (final width in [390.0, 360.0]) {
      await _pump(t, [_sale], width: width);
      await _tap(t, find.text('Enter the day'));
      expect(find.text('Agent: Al Noor Travels\n$number'), findsOneWidget);
      await _tap(t, find.text('Go back'));
      await _tap(t, _in(_card(one), 'Jeddah Airport › Makkah hotel').first);
      expect(
        find.text(
          'Al Noor Travels · 6 passengers\nAgent: Al Noor Travels\n'
          '$number',
        ),
        findsOneWidget,
      );
      expect(t.takeException(), isNull, reason: '$width');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a refused save keeps the window and what was typed', (t) async {
    await _pump(t, [_sale], refuse: Exception('permission-denied'));
    await _tap(t, find.text('Enter the day'));
    await _tap(t, find.text('Day of the pick-up'));
    await _choose(t, '12');
    await _tap(t, find.text('Save'));
    expect(find.text('Fill in the transfer'), findsOneWidget);
    expect(find.text('Tuesday, 12 January 2027'), findsOneWidget);
    expect(_screen(), contains('bookings.update'));
  });

  testWidgets('a login that may not change bookings sees the list and no '
      'button', (t) async {
    await _pump(t, [_sale], me: opsAccounts);
    expect(find.text('Transfers without a day'), findsOneWidget);
    expect(find.text('Enter the day'), findsNothing);
    await _tap(t, find.byKey(const ValueKey('undated-$three')));
    expect(find.text('Day not entered'), findsWidgets);
    expect(find.text('Fill in'), findsNothing);
  });

  testWidgets('the trip window says what is missing, whose sale it is and what '
      'the invoice says, and fills in the hour', (t) async {
    final saved = <BookingComponent>[];
    await _pump(t, [_sale], saved: saved);
    await _tap(t, _in(_card(one), 'Jeddah Airport › Makkah hotel').first);
    expect(find.text('Time not entered.'), findsOneWidget);
    for (final words in [
      'Agent',
      'MF-INV-270102-0012',
      'On the invoice',
      _first,
    ]) {
      expect(find.text(words), findsWidgets, reason: words);
    }
    expect(
      find.textContaining('The day is read in the words of the invoice.'),
      findsOneWidget,
    );
    await _tap(t, find.text('Fill in'));
    expect(find.text('Day of the pick-up'), findsNothing);
    await _tap(t, find.text('Pick-up time'));
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await _tap(t, find.text('Save'));
    final line = saved.single;
    expect(line.fields['pickupTime'], '12:00');
    expect(line.fields['serviceDate'], '2027-01-10');
    expect(line.fields['pax'], '6');
    expect(line.startAt, DateTime.utc(2027, 1, 10, 7));
    // 12:00 at Jeddah Airport is an hour away.
    expect(_in(_card(one), 'Starts in 1 h 00 min'), findsOneWidget);
  });

  testWidgets('a driver put on a transfer that is known by its words stays on '
      'its day', (t) async {
    final fake = await _pump(t, [_sale]);
    await fake.run(
      const OpsCommand(
        number: 'MF-BKG-270102-0012',
        cid: 'inv1',
        action: OpsAction.assignDriver,
        expected: 'requested',
        driver: DriverChoice(name: 'Usman Sample', phone: '+966 50 0000000'),
      ),
    );
    await t.pump();
    expect(_in(_card(one), 'Usman Sample'), findsWidgets);
    expect(_in(_card(one), 'Mark on the way'), findsOneWidget);
    await _tap(t, _in(_card(one), 'Mark on the way'));
    expect(fake.rawDoc('MF-BKG-270102-0012')['ops'], {
      'inv1': containsPair('day', '2027-01-10'),
    });
    expect(_in(_card(one), 'Mark picked up'), findsOneWidget);
  });

  testWidgets('a cancelled invoice takes its transfers off the board; one with '
      'a driver says so and waits for a person', (t) async {
    const sold = 'MF-INV-270102-0012';
    final fake = await _pump(t, [_sale], cancelled: {sold});
    expect(find.text('Transfers without a day'), findsNothing);
    expect(find.text('Next days with transfers'), findsNothing);
    final off = allTrips([_sale], cancelledInvoices: {sold}).first;
    expect(
      (off.step, off.reasonTitle, off.reasonText),
      (TripStep.cancelled, 'Cancelled', 'Invoice $sold was cancelled'),
    );
    expect(find.text('Assign driver'), findsNothing);

    await fake.run(
      const OpsCommand(
        number: 'MF-BKG-270102-0012',
        cid: 'inv1',
        action: OpsAction.assignDriver,
        expected: 'requested',
        driver: DriverChoice(name: 'Usman Sample', phone: '+966 50 0000000'),
      ),
    );
    await t.pump();
    expect(_in(_card(one), 'Usman Sample'), findsWidgets);
    expect(_in(_card(one), 'Invoice $sold was cancelled'), findsOneWidget);
    // A booking the staff made is not the invoice's to take off.
    final staff = ConfirmedBooking.fromMap('MF-BKG-9', {
      'number': 'MF-BKG-9',
      'stage': 'confirmed',
      'invoiceNumber': sold,
      'components': [
        {
          'id': 'c1',
          'kind': 'transport',
          'startAt': '2027-01-10T09:30:00.000Z',
          'fields': {'route': 'Jeddah to Makkah', 'vehicle': 'HiAce'},
        },
      ],
    });
    expect(
      allTrips([staff], cancelledInvoices: {sold}).single.step,
      TripStep.requested,
    );
  });

  testWidgets('the window of such a transfer gives the invoice as the reason, '
      'not the booking', (t) async {
    const sold = 'MF-INV-270102-0012';
    await _pump(t, [_sale], cancelled: {sold});
    await _tap(t, find.text('List'));
    await _tap(t, find.textContaining('Jeddah Airport › Makkah hotel').first);
    expect(find.text('Invoice $sold was cancelled'), findsWidgets);
    expect(
      find.text('Cancelled on the booking. Change it there.'),
      findsNothing,
    );
  });

  testWidgets('two vehicles are two vehicles, never two passengers', (t) async {
    await _pump(t, [
      _ofInvoice([
        ('Transport · Jeddah Airport › Makkah · HiAce · 10 Jan 2027', 2),
      ], agent: false),
    ]);
    expect(find.textContaining('HiAce × 2'), findsWidgets);
    expect(_screen(), isNot(contains('2 passengers')));
    expect(find.text('Passengers not entered'), findsOneWidget);
    expect(_screen(), isNot(contains('Customer:')), reason: 'he travels');
  });

  testWidgets('who paid for one traveller is no transfer, a cancelled sale '
      'leaves the list, the last sale stands first', (t) async {
    final older = _ofInvoice(
      [('Transport Jeddah to Makkah', 1)],
      number: '261201-0003',
      sold: DateTime.utc(2026, 12),
    );
    final off = older.copyWith(stage: BookingStage.cancelled);
    await _pump(t, [
      _ofInvoice([
        ('Transport · ADEEL SAMPLE · Passport ZZ0000001', 1),
      ], number: '270103-0001'),
      older,
      _sale,
    ]);
    expect(_screen(), isNot(contains('ZZ0000001')));
    expect(_screen(), isNot(contains('ADEEL SAMPLE')));
    expect(
      [
        for (final x in undatedTrips(allTrips([older, _sale]), _day)) x.key,
      ],
      [three, 'MF-BKG-261201-0003#inv1'],
    );
    expect(undatedTrips(allTrips([off]), _day), isEmpty);
  });

  testWidgets('a long list keeps the board in sight', (t) async {
    await _pump(t, [
      _ofInvoice([
        for (var i = 0; i < 7; i++) ('Transport Makkah ziyarat $i', 1),
        (_first, 1),
      ]),
    ]);
    expect(find.text('Day not entered'), findsNWidgets(3));
    await _tap(t, find.text('Show all 7'));
    expect(find.text('Day not entered'), findsNWidgets(7));
    await _tap(t, find.text('Show fewer'));
    expect(find.text('Day not entered'), findsNWidgets(3));
  });

  for (final width in [1408.0, 1118.0, 820.0, 390.0, 360.0]) {
    testWidgets('nothing is cut or runs over at $width, day and night', (
      t,
    ) async {
      for (final dark in [false, true]) {
        setConsoleBrightness(dark);
        addTearDown(() => setConsoleBrightness(false));
        await _pump(t, [
          _sale,
          _ofInvoice([
            (
              'Transport: Airport transfer - Madinah Airport Prince Mohammad '
                  'bin Abdulaziz to Sample Towers and Residences Madinah - '
                  'Toyota Coaster x 2 @ SAR 1,350',
              2,
            ),
            ('Transport', 1),
          ], number: '270104-0002'),
        ], width: width);
        expect(t.takeException(), isNull, reason: 'dark: $dark');
        expect(find.text('Route not entered'), findsOneWidget);
        expect(_screen(), isNot(contains('1,350')));
        await t.pumpWidget(const SizedBox());
      }
    });
  }

  test('every way a transfer is sold: on its day, or in the list, as the '
      'words of the shared cases say', () {
    final cases =
        jsonDecode(
              File('tool/rules/transfers.fixtures.json').readAsStringSync(),
            )
            as List;
    for (final c in cases.cast<Map>()) {
      final items = (c['items'] as List).cast<Map>();
      final words = c['words'] as List;
      for (var i = 0; i < items.length; i++) {
        if (words[i] == null) continue;
        final trips = allTrips([
          _ofInvoice([
            ('${items[i]['title']}', (items[i]['qty'] as num).toInt()),
          ]),
        ]);
        final day = (words[i] as Map)['day'];
        expect(
          trips.single.day,
          day == null ? isNull : OpsDay.tryParse('$day'),
          reason: '${c['name']}',
        );
        expect(undatedTrips(trips, _day).length, day == null ? 1 : 0);
        expect(
          '${trips.single.route} ${trips.single.vehicle} '
          '${trips.single.words}',
          isNot(matches(RegExp(r'SAR|PKR|Rs\b'))),
        );
      }
    }
  });
}
