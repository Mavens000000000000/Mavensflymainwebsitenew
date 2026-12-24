// A transfer the server follows on its invoice (functions/invoice-
// transfers.js): what the board says when the two disagree, and that one
// transfer is one card. The twin of the hotel's rules (D17,
// ops_stay_logic_test.dart), by the same code (invoice_link.dart).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/ops/invoice_link.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';
import 'package:mavensfly/features/admin/ops/stay_reads.dart';
import 'package:mavensfly/features/admin/ops/transport_dispatch.dart';
import 'package:mavensfly/features/admin/ops/trip_logic.dart';

import 'support/fake_ops_writer.dart';
import 'support/ops_sample_days.dart';

const _inv = 'MF-INV-270102-0012';
const _bkg = 'MF-BKG-270102-0012';
const _today = OpsDay(2027, 1, 10);

/// 08:00 UTC on Sunday 10 January 2027: 11:00 in Makkah.
final _now = DateTime.utc(2027, 1, 10, 8);

/// The transfer [id] as the server keeps it on its booking.
Map<String, dynamic> _ride({
  String id = 'inv1',
  String day = '2027-01-10',
  String time = '14:30',
  String status = 'draft',
  Map<String, dynamic> fields = const {},
}) => {
  'id': id,
  'kind': 'transport',
  'status': status,
  'pax': 6,
  'deadlines': const [],
  'fields': {
    'title': 'Transport · Jeddah Airport › Makkah hotel · HiAce',
    'route': 'Jeddah Airport › Makkah hotel',
    'vehicle': 'HiAce',
    'pax': '6',
    if (day.isNotEmpty) 'serviceDate': day,
    if (time.isNotEmpty) 'pickupTime': time,
    'travellers': 'Adeel Sample\nSana Sample',
    ...fields,
  },
};

ConfirmedBooking _booking(
  List<Map<String, dynamic>> rides, {
  Map<String, dynamic> links = const {},
  Map<String, dynamic> ops = const {},
  String stage = 'confirmed',
  String invoice = _inv,
}) => ConfirmedBooking.fromMap(_bkg, {
  'number': _bkg,
  'stage': stage,
  'customerName': 'Al Noor Travels',
  'partyType': 'b2b',
  'dept': 'umrah',
  'invoiceNumber': invoice,
  'fromInvoice': true,
  'createdAt': '2027-01-02T07:00:00.000Z',
  'updatedAt': '2027-01-02T07:00:00.000Z',
  'components': rides,
  'invoiceTransfers': links,
  'ops': ops,
});

const _named = {
  'driverName': 'Usman Sample',
  'driverContact': '+966 50 0000000',
};

/// The one transfer of a booking whose link holds [kept].
TripView _trip(
  Map<String, dynamic> kept, {
  Map<String, dynamic>? ride,
  Map<String, dynamic> ops = const {},
  String stage = 'confirmed',
  Set<String> cancelled = const {},
}) => allTrips([
  _booking(
    [ride ?? _ride(fields: _named)],
    links: {
      'inv1': {'invoice': _inv, 'doc': 'i1', ...kept},
    },
    ops: ops,
    stage: stage,
  ),
], cancelledInvoices: cancelled).single;

List<String> _ids(ConfirmedBooking b) => [
  for (final t in allTrips([b])) t.line.id,
];

void main() {
  group('what the server keeps beside a transfer', () {
    test('nothing kept, nothing said', () {
      final t = _trip(const {});
      expect((t.mismatch, t.sold, t.invoice), ('', true, _inv));
      expect(t.link!.doc, 'i1');
    });

    test('odd shapes read as nothing', () {
      for (final odd in [
        'text',
        7,
        const ['x'],
        null,
      ]) {
        final b = _booking([_ride()], links: {'inv1': odd});
        expect(InvoiceLink.ofTrip(b, 'inv1'), isNull);
        expect(allTrips([b]).single.mismatch, '');
      }
      final b = _booking(
        [_ride()],
        links: {
          'inv1': {'invoice': 7, 'says': 'x', 'gone': null},
        },
      );
      expect(allTrips([b]).single.mismatch, '');
      expect(allTrips([b]).single.invoice, _inv, reason: 'the booking’s own');
    });

    test('a stay’s link is not a transfer’s', () {
      final b = ConfirmedBooking.fromMap('B1', {
        'invoiceStays': {
          'inv1': {'invoice': _inv},
        },
      });
      expect(InvoiceLink.of(b, 'inv1'), isNotNull);
      expect(InvoiceLink.ofTrip(b, 'inv1'), isNull);
    });
  });

  group('a transfer and its invoice', () {
    test('the invoice says something else, in the order a dispatcher asks', () {
      final t = _trip({
        'kept': 'desk',
        'says': {
          'vehicle': 'Coaster',
          'pax': '12',
          'day': '2027-01-12',
          'route': 'Jeddah Airport › Madinah',
        },
      });
      expect(
        t.mismatch,
        'Invoice $_inv now says: day 12 Jan 2027 · route Jeddah Airport › '
        'Madinah · vehicle Coaster · passengers 12',
      );
      expect(t.sold, isTrue, reason: 'amber: it is still sold');
      expect(t.boardDay, _today, reason: 'where its driver was sent');
    });

    test('it goes when the desk types what the invoice says', () {
      const says = {
        'says': {'day': '2027-01-10', 'time': '14:30'},
      };
      expect(_trip(says).mismatch, '');
      expect(
        _trip(
          says,
          ride: _ride(time: '15:00', fields: _named),
        ).mismatch,
        'Invoice $_inv now says: time 14:30',
      );
    });

    test('the invoice no longer has it: which way it went, in red', () {
      for (final (gone, words) in [
        ('removed', 'Taken off invoice $_inv'),
        ('cancelled', 'Invoice $_inv was cancelled'),
        ('deleted', 'Invoice $_inv was deleted'),
        ('moved', 'This sale is on another booking'),
      ]) {
        final t = _trip({'gone': gone, 'kept': 'desk'});
        expect((t.mismatch, t.sold), (words, false));
        expect(t.step, TripStep.driverAssigned, reason: 'it still stands');
      }
    });

    test('a cancelled or declined transfer is flagged for nothing', () {
      for (final status in ['cancelled', 'declined']) {
        expect(
          _trip({'gone': 'removed'}, ride: _ride(status: status)).mismatch,
          '',
        );
      }
      expect(_trip({'gone': 'removed'}, stage: 'cancelled').mismatch, '');
    });

    test('cancelled by the server: the reason stands beside Cancelled', () {
      for (final (kept, why) in [
        ({'gone': 'removed', 'by': 'sync'}, 'Taken off invoice $_inv'),
        ({'gone': 'cancelled', 'by': 'sync'}, 'Invoice $_inv was cancelled'),
        ({'gone': 'moved', 'by': 'sync'}, 'This sale is on another booking'),
        (
          {'gone': 'removed', 'by': 'sync', 'twin': 'trvT1'},
          'A second record of the same transfer',
        ),
        // Not the server's: no reason of the invoice is made up.
        ({'gone': 'removed'}, ''),
      ]) {
        final t = _trip(kept, ride: _ride(status: 'cancelled'));
        expect((t.reasonTitle, t.reasonText), ('Cancelled', why));
      }
    });

    test('the list of invoices is asked only about what the server does not '
        'follow', () {
      final linked = _booking(
        [_ride()],
        links: {
          'inv1': {'invoice': _inv},
        },
      );
      expect(asksItsInvoice(linked), isFalse);
      expect(asksItsInvoice(_booking([_ride()])), isTrue);
      // The server has the word: it cancels the transfer, or says why not.
      final t = _trip(const {}, cancelled: {_inv});
      expect((t.step, t.mismatch), (TripStep.driverAssigned, ''));
    });

    test('a transfer of a second invoice names that one', () {
      final b = _booking(
        [_ride()],
        links: {
          'inv1': {'invoice': _inv},
        },
        invoice: 'MF-INV-270103-0099',
      );
      expect(allTrips([b]).single.invoice, _inv);
    });
  });

  // An invoice that says "Transport" and a price, with its transfers in the
  // rows of the travel box: the line keeps the price and is no transfer.
  group('one transfer, one card', () {
    ConfirmedBooking sale({
      Map<String, dynamic> line = const {},
      String lineDay = '',
      String rowStatus = 'draft',
      Map<String, dynamic> ops = const {},
    }) => _booking(
      [
        {
          'id': 'inv1',
          'kind': 'transport',
          'status': 'draft',
          'fields': {
            'title': 'Transport',
            if (lineDay.isNotEmpty) 'serviceDate': lineDay,
            ...line,
          },
        },
        _ride(id: 'trvT1', status: rowStatus),
        _ride(id: 'trvT2', day: '2027-01-15'),
      ],
      links: {
        'inv1': {'invoice': _inv, 'twin': 'trvT1'},
        for (final id in ['trvT1', 'trvT2']) id: {'invoice': _inv},
      },
      ops: ops,
    );

    test('the bare line is not shown, nor asked for a day', () {
      expect(_ids(sale()), ['trvT1', 'trvT2']);
      expect(undatedTrips(allTrips([sale()]), _today), isEmpty);
      expect(_ids(sale(lineDay: '2027-01-10')), ['trvT1', 'trvT2']);
    });

    test('it is shown when it may be a transfer of its own', () {
      for (final b in [
        sale(line: _named),
        sale(line: {'driverContact': '+966 50 0000000'}),
        sale(lineDay: '2027-01-12'),
        sale(rowStatus: 'cancelled'),
        sale(
          ops: {
            'inv1': {'status': 'onTheWay', 'day': '2027-01-10'},
          },
        ),
      ]) {
        expect(_ids(b), ['inv1', 'trvT1', 'trvT2']);
      }
    });
  });

  group('the window of a trip', () {
    Future<FakeOpsWriter> pump(
      WidgetTester t,
      ConfirmedBooking b, {
      List<Map<String, dynamic>> history = const [],
      Object? broken,
    }) async {
      t.view.physicalSize = const Size(1192, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final fake = FakeOpsWriter([b], clock: () => _now);
      await t.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            staffSelfProvider.overrideWith(
              (ref) => Stream.value(opsSystemAdmin),
            ),
            staffListProvider.overrideWith(
              (ref) => Stream.value(sampleStaff()),
            ),
            confirmedBookingsProvider.overrideWith((ref) => fake.bookings),
            opsRangeBookingsProvider.overrideWith(
              (ref, key) => Stream.value(const OpsRangeResult([])),
            ),
            transportDriversProvider.overrideWith((ref) => fake.savedDrivers),
            opsClockProvider.overrideWithValue(() => _now),
            opsWriterProvider.overrideWithValue(fake),
            stayReaderProvider.overrideWithValue((
              timeline: (number, lineId) async {
                if (broken != null) throw broken;
                return history;
              },
              invoice: (_) async => throw StateError('no payment is asked'),
            )),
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

    Future<void> open(WidgetTester t) async {
      await t.tap(find.textContaining('Jeddah Airport › Makkah hotel').first);
      await t.pumpAndSettle();
    }

    final sold = _booking(
      [_ride(fields: _named)],
      links: {
        'inv1': {
          'invoice': _inv,
          'kept': 'desk',
          'says': {'day': '2027-01-12'},
        },
      },
    );

    testWidgets('the card says what the invoice says now; its history says who '
        'changed what', (t) async {
      await pump(
        t,
        sold,
        history: [
          {
            'what': 'Invoice $_inv says something else',
            'detail': 'Day 12 Jan 2027',
            'by': 'automatic check',
            'at': '2027-01-09T09:00:00.000Z',
            'componentIds': ['inv1'],
          },
          {
            'what': 'Updated Transport',
            'detail': '',
            'by': opsEditor.email,
            'at': '2027-01-08T09:00:00.000Z',
            'componentIds': ['inv1'],
            'changes': [
              {
                'componentId': 'inv1',
                'field': 'time',
                'from': '',
                'to': '14:30',
              },
            ],
          },
        ],
      );
      const flag = 'Invoice $_inv now says: day 12 Jan 2027';
      expect(find.text(flag), findsOneWidget);
      await open(t);
      expect(find.text(flag), findsNWidgets(2));
      expect(
        find.text(
          'Staff made this transfer or have worked on it, so it was not '
          'changed by itself. Cancel or correct it on the booking.',
        ),
        findsOneWidget,
      );
      expect(find.text('Day 12 Jan 2027'), findsOneWidget);
      expect(
        find.textContaining('Updated Transport · Sana K.'),
        findsOneWidget,
      );
      expect(find.text('Time none › 14:30'), findsOneWidget);
      expect(find.textContaining('Payment'), findsNothing);
    });

    testWidgets('a history that cannot be read hides nothing else', (t) async {
      await pump(t, sold, broken: StateError('offline'));
      await open(t);
      expect(
        find.text('The changes made on the booking could not be loaded.'),
        findsOneWidget,
      );
      expect(find.text('Usman Sample'), findsWidgets);
    });

    testWidgets('cancelled by itself: the window says why, and that it comes '
        'back', (t) async {
      final fake = await pump(
        t,
        _booking(
          [_ride(status: 'cancelled')],
          links: {
            'inv1': {'invoice': _inv, 'gone': 'removed', 'by': 'sync'},
          },
        ),
      );
      expect(fake.rawDoc(_bkg)['number'], _bkg);
      await t.tap(find.text('List'));
      await t.pumpAndSettle();
      await open(t);
      expect(find.text('Taken off invoice $_inv'), findsWidgets);
      expect(
        find.text(
          'Cancelled by itself, because the invoice no longer has this '
          'transfer. If the invoice gets it back, the transfer comes back '
          'too.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Cancelled on the booking. Change it there.'),
        findsNothing,
      );
    });
  });
}
