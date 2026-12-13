// Air tickets on Departures (time limit, free void, mark issued) and
// ticket refunds, reissues and date changes on a booking.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/ticket_changes.dart';
import 'package:mavensfly/features/admin/booking_departures.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';
import 'package:mavensfly/features/admin/ticket_changes_panel.dart';
import 'package:mavensfly/features/admin/ticket_issue.dart';

// 9 Dec 2026, 15:00 in Lahore.
final _now = DateTime.utc(2026, 12, 9, 10);

BookingDeadline _limit(DateTime at) =>
    BookingDeadline(kind: DeadlineKind.ticketing, at: at);

BookingComponent _flight(String id,
        {DateTime? limit,
        String pnr = '',
        String tickets = '',
        String issuedAt = '',
        ComponentStatus status = ComponentStatus.requested,
        List<BookingDeadline> more = const []}) =>
    BookingComponent(
      id: id,
      kind: 'flight',
      status: tickets.isEmpty ? status : ComponentStatus.confirmed,
      supplierRef: pnr,
      deadlines: [if (limit != null) _limit(limit), ...more],
      fields: {
        'airline': 'Saudia',
        'from': 'LHE',
        'to': 'JED',
        if (tickets.isNotEmpty) 'ticketNumbers': tickets,
        if (issuedAt.isNotEmpty) 'issuedAt': issuedAt,
      },
    );

ConfirmedBooking _b(String n, String name, List<BookingComponent> components,
        {DateTime? travel,
        BookingStage stage = BookingStage.confirmed,
        List<BookingTask> tasks = const [],
        List<TicketChange> changes = const []}) =>
    ConfirmedBooking(
      number: n,
      customerName: name,
      stage: stage,
      travelStartAt: travel ?? DateTime.utc(2027, 2, 1),
      components: components,
      tasks: tasks,
      ticketChanges: changes,
    );

class _FakeIssuer implements TicketIssuer {
  final calls = <String>[];
  Object? fail;
  @override
  Future<void> issue(String bookingNumber, String componentId,
      {required String pnr, required String ticketNumbers}) async {
    if (fail != null) throw fail!;
    calls.add('$bookingNumber/$componentId/$pnr/$ticketNumbers');
  }
}

class _FakeWriter implements TicketChangeWriter {
  final calls = <String>[];
  TicketChange? added;
  Object? fail;
  @override
  Future<void> add(String n, TicketChange c) async {
    if (fail != null) throw fail!;
    added = c;
    calls.add('add $n');
  }

  @override
  Future<void> settle(String n, TicketChange c) async => calls.add('settle $n ${c.id}');
  @override
  Future<void> remove(String n, TicketChange c) async => calls.add('remove $n ${c.id}');
}

const _refund = TicketChange(
    id: 'r1',
    kind: TicketChangeKind.refund,
    passenger: 'Ali Raza 065-1234567890',
    farePkr: 185000,
    airlinePenaltyPkr: 25000,
    ourChargePkr: 5000);
const _dateChange = TicketChange(
    id: 'd1',
    kind: TicketChangeKind.dateChange,
    passenger: 'Sara Raza',
    farePkr: 12000,
    airlinePenaltyPkr: 15000,
    ourChargePkr: 3000,
    newDate: '2027-01-15',
    settledAt: '2026-12-09T10:00:00.000Z',
    settledBy: 'ops@example.test');

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<void> _pump(WidgetTester t, Widget child,
    {double width = 1144, bool dark = false, List overrides = const []}) async {
  t.view.physicalSize = Size(width, 1600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  if (dark) {
    setConsoleBrightness(true);
    addTearDown(() => setConsoleBrightness(false));
  }
  await t.pumpWidget(ProviderScope(
    overrides: [...overrides],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ));
  await _settle(t);
}

void main() {
  group('an air ticket on the desk', () {
    test('the Pakistan clock and the time left, in words', () {
      expect(pakistanClock(DateTime.utc(2026, 12, 12, 18, 59)),
          '12 Dec 2026, 23:59 PKT');
      expect(pakistanClock(DateTime.utc(2026, 12, 12, 19, 30)),
          '13 Dec 2026, 00:30 PKT');
      expect(timeLeft(_now.add(const Duration(minutes: 40)), _now),
          'in 40 minutes');
      expect(timeLeft(_now.add(const Duration(hours: 5)), _now), 'in 5 hours');
      expect(timeLeft(_now.add(const Duration(hours: 1)), _now), 'in 1 hour');
      expect(timeLeft(_now.add(const Duration(days: 3)), _now), 'in 3 days');
      expect(timeLeft(_now.subtract(const Duration(hours: 3)), _now),
          'passed 3 hours ago');
    });

    test('not issued: the time limit, how long is left, and how urgent', () {
      final none = TicketLine(_flight('c1', pnr: 'ABC123'), _now);
      expect(none.title, 'Air ticket · Saudia · LHE–JED · PNR ABC123');
      expect(none.status, 'Not issued · no time limit recorded');
      expect(none.urgent, isFalse);
      final far = TicketLine(
          _flight('c1', limit: DateTime.utc(2026, 12, 12, 18, 59)), _now);
      expect(far.status,
          'Not issued · time limit 12 Dec 2026, 23:59 PKT (in 3 days)');
      expect(far.urgent, isFalse);
      final soon = TicketLine(
          _flight('c1', limit: _now.add(const Duration(hours: 5))), _now);
      expect(soon.urgent, isTrue);
      final gone = TicketLine(
          _flight('c1', limit: _now.subtract(const Duration(hours: 3))), _now);
      expect(gone.status, contains('(passed 3 hours ago)'));
      expect(gone.urgent, isTrue);
      // The earliest of two limits is the one that counts.
      final two = TicketLine(
          _flight('c1',
              limit: _now.add(const Duration(days: 4)),
              more: [_limit(_now.add(const Duration(days: 2)))]),
          _now);
      expect(two.status, contains('(in 2 days)'));
    });

    test('issued: free void until the end of the Pakistan day of issue', () {
      final today = TicketLine(
          _flight('c1', pnr: 'ABC123', tickets: '065-1', issuedAt: '2026-12-09'),
          _now);
      expect(today.ticketed, isTrue);
      expect(today.urgent, isFalse);
      expect(today.status,
          'Issued · free void until 9 Dec 2026, 23:59 PKT (in 8 hours)');
      final yesterday = TicketLine(
          _flight('c1', pnr: 'ABC123', tickets: '065-1', issuedAt: '2026-12-08'),
          _now);
      expect(yesterday.status, 'Issued');
      // A void window typed on the service wins over the rule.
      final typed = TicketLine(
          _flight('c1', pnr: 'ABC123', tickets: '065-1', issuedAt: '2026-12-08',
              more: [
                BookingDeadline(
                    kind: DeadlineKind.voidWindow,
                    at: _now.add(const Duration(hours: 2)))
              ]),
          _now);
      expect(typed.status, contains('(in 2 hours)'));
      // Confirmed with no ticket number is not issued.
      expect(
          TicketLine(
                  _flight('c1', pnr: 'ABC123', status: ComponentStatus.confirmed),
                  _now)
              .ticketed,
          isFalse);
    });

    test('marking issued: confirmed, ticketed today, the limit taken off, the '
        'task done, everything else kept', () {
      final free = BookingDeadline(
          kind: DeadlineKind.freeCancel, at: DateTime.utc(2026, 12, 20));
      final fresh = _b('MF-BKG-1', 'Ali', [
        _flight('c1', limit: DateTime.utc(2026, 12, 12), more: [free]),
        const BookingComponent(id: 'c2', kind: 'hotel'),
      ], tasks: const [
        BookingTask(code: 'c1:issue', title: 'Ticket issued', componentId: 'c1'),
        BookingTask(code: 'c1:sent', title: 'Ticket sent', componentId: 'c1'),
      ]);
      // 21:30 UTC on the 9th is already the 10th in Lahore.
      final r = withTicketIssued(fresh, 'c1',
          pnr: ' ABC123 ',
          ticketNumbers: '065-1234567890\n065-1234567891',
          by: 'ops@example.test',
          now: DateTime.utc(2026, 12, 9, 21, 30));
      final next = (r as FreshNext).next;
      final c = next.components.first;
      expect(c.status, ComponentStatus.confirmed);
      expect(c.supplierRef, 'ABC123');
      expect(c.isConfirmed, isTrue);
      expect(c.fields['ticketNumbers'], '065-1234567890\n065-1234567891');
      expect(c.fields['issuedAt'], '2026-12-10');
      expect(c.fields['airline'], 'Saudia');
      expect(c.deadlines.map((d) => d.kind), [DeadlineKind.freeCancel]);
      expect(c.confirmedAt, DateTime.utc(2026, 12, 9, 21, 30));
      expect(next.components.last.kind, 'hotel');
      expect(next.tasks.first.state, TaskState.done);
      expect(next.tasks.first.doneBy, 'ops@example.test');
      expect(next.tasks.last.state, TaskState.pending);
      expect(flightTicketed(c), isTrue);

      String refusal(FreshChange c) => (c as FreshRefused).message;
      FreshChange go(ConfirmedBooking b, String id,
              {String pnr = 'ABC', String tk = '065-1'}) =>
          withTicketIssued(b, id,
              pnr: pnr, ticketNumbers: tk, by: 'x', now: _now);
      expect(refusal(go(next, 'c1')),
          'This ticket is already marked issued. Nothing was saved.');
      expect(refusal(go(fresh, 'c2')),
          'This air ticket is no longer on the booking. Nothing was saved.');
      expect(refusal(go(fresh, 'gone')), contains('no longer on the booking'));
      expect(refusal(go(fresh, 'c1', tk: ' ')),
          'Write the PNR and the ticket number first.');
      expect(refusal(go(fresh.copyWith(stage: BookingStage.cancelled), 'c1')),
          'This booking was cancelled. Nothing was saved.');
    });

    test('the tickets-to-issue list: any travel date, soonest limit first, '
        'no limit last', () {
      final q = ticketQueue([
        _b('MF-BKG-1', 'No limit', [_flight('c1')]),
        _b('MF-BKG-2', 'Later', [_flight('c1', limit: DateTime.utc(2026, 12, 20))]),
        _b('MF-BKG-3', 'Sooner', [
          _flight('c1', tickets: '065-1', pnr: 'A'),
          _flight('c2', limit: DateTime.utc(2026, 12, 10)),
        ]),
        _b('MF-BKG-4', 'All issued', [_flight('c1', tickets: '065-1', pnr: 'A')]),
        _b('MF-BKG-5', 'Cancelled', [_flight('c1')],
            stage: BookingStage.cancelled),
        _b('MF-BKG-6', 'Travelled', [_flight('c1')],
            travel: DateTime.utc(2026, 12, 1)),
        _b('MF-BKG-7', 'Line cancelled',
            [_flight('c1', status: ComponentStatus.cancelled)]),
        _b('MF-BKG-8', 'Hotel only', [const BookingComponent(id: 'c1', kind: 'hotel')]),
      ], _now);
      expect(q.map((d) => d.booking.number), ['MF-BKG-3', 'MF-BKG-2', 'MF-BKG-1']);
    });
  });

  final bookings = [
    _b('MF-BKG-1', 'Urgent Group',
        [_flight('c1', pnr: 'ABC123', limit: _now.add(const Duration(hours: 5)))],
        travel: DateTime.utc(2026, 12, 15)),
    _b('MF-BKG-2', 'Issued Today',
        [_flight('c1', pnr: 'XYZ789', tickets: '065-1', issuedAt: '2026-12-09')],
        travel: DateTime.utc(2026, 12, 16)),
    _b('MF-BKG-3', 'Far Away', [_flight('c1', limit: DateTime.utc(2026, 12, 20))],
        travel: DateTime.utc(2027, 6, 1)),
  ];

  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1280.0]) {
      testWidgets(
          'Departures at W ${w.toInt()}${dark ? ' at night' : ''}: each ticket '
          'with its limit or void window, and one press to mark it issued',
          (t) async {
        final pressed = <String>[];
        await _pump(
            t,
            SizedBox(
                height: 1500,
                child: BookingDepartures(
                    bookings: bookings,
                    now: _now,
                    onIssue: (b, c) => pressed.add('${b.number}/${c.id}'))),
            width: w,
            dark: dark);
        expect(t.takeException(), isNull);
        expect(find.textContaining('PNR ABC123 · Not issued · time limit '
            '9 Dec 2026, 20:00 PKT (in 5 hours)'), findsOneWidget);
        expect(find.textContaining('PNR XYZ789 · Issued · free void until '
            '9 Dec 2026, 23:59 PKT (in 8 hours)'), findsOneWidget);
        expect(find.text('Tickets to issue (2)'), findsOneWidget);
        expect(
            find.text('1 with a ticket time limit passed or inside 24 hours'),
            findsOneWidget);
        // Only the unissued ticket has the button.
        expect(find.text('Mark issued'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('ticket-issue-MF-BKG-1-c1')));
        expect(pressed, ['MF-BKG-1/c1']);
        // The far booking is outside 30 days but still owes a ticket.
        expect(find.text('MF-BKG-3 · Far Away'), findsNothing);
        await t.tap(find.byKey(const ValueKey('departures-tickets-only')));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.text('MF-BKG-3 · Far Away'), findsOneWidget);
        expect(find.text('MF-BKG-2 · Issued Today'), findsNothing);
      });
    }
  }

  testWidgets('a view-only login sees the limits and no Mark issued', (t) async {
    await _pump(t,
        SizedBox(height: 900, child: BookingDepartures(bookings: bookings, now: _now)));
    expect(find.textContaining('Not issued · time limit'), findsOneWidget);
    expect(find.text('Mark issued'), findsNothing);
  });

  testWidgets('Mark issued asks for the PNR and ticket number, then saves',
      (t) async {
    final issuer = _FakeIssuer();
    await _pump(
        t,
        TicketIssueDialog(
            booking: bookings.first, component: bookings.first.components.first),
        overrides: [ticketIssuerProvider.overrideWithValue(issuer)]);
    // The PNR already on the service is filled in.
    expect(find.text('ABC123'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('ticket-issue-save')));
    await _settle(t);
    expect(find.text('Write the PNR and the ticket number first.'), findsOneWidget);
    expect(issuer.calls, isEmpty);
    await t.enterText(
        find.byKey(const ValueKey('ticket-issue-numbers')), '065-1234567890');
    issuer.fail = const BookingSaveRefused(
        'This ticket is already marked issued. Nothing was saved.');
    await t.tap(find.byKey(const ValueKey('ticket-issue-save')));
    await _settle(t);
    expect(find.text('This ticket is already marked issued. Nothing was saved.'),
        findsOneWidget);
    issuer.fail = null;
    await t.tap(find.byKey(const ValueKey('ticket-issue-save')));
    await _settle(t);
    expect(issuer.calls, ['MF-BKG-1/c1/ABC123/065-1234567890']);
  });

  group('ticket refunds, reissues and date changes', () {
    test('the money each way', () {
      // Refund: 185,000 ticket, airline keeps 25,000, we keep 5,000.
      expect(_refund.customerPkr, 155000);
      expect(_refund.airlinePkr, 160000);
      expect(ticketChangeMoneyLine(_refund),
          'Return to customer PKR 155,000 · airline refunds us PKR 160,000');
      // Date change: 12,000 fare difference + 15,000 penalty + 3,000 ours.
      expect(_dateChange.customerPkr, 30000);
      expect(_dateChange.airlinePkr, 27000);
      expect(ticketChangeMoneyLine(_dateChange),
          'Collect from customer PKR 30,000 · we pay the airline PKR 27,000');
      final t = TicketChangeTotals(const [_refund, _dateChange]);
      expect(t.refundsToPayPkr, 155000);
      // The date change is already collected.
      expect(t.toCollectPkr, 0);
      expect(t.airlinePenaltiesPkr, 40000);
      expect(t.ourChargesPkr, 8000);
    });

    test('what cannot be saved, in plain words', () {
      TicketChange c(
              {String p = 'Ali',
              int fare = 100,
              int pen = 0,
              int ours = 0,
              String date = '',
              TicketChangeKind k = TicketChangeKind.refund}) =>
          TicketChange(
              id: 'x',
              kind: k,
              passenger: p,
              farePkr: fare,
              airlinePenaltyPkr: pen,
              ourChargePkr: ours,
              newDate: date);
      expect(ticketChangeProblem(c()), isNull);
      expect(ticketChangeProblem(c(p: ' ')), contains('passenger name'));
      expect(ticketChangeProblem(c(fare: 0)), contains('ticket amount'));
      expect(ticketChangeProblem(c(pen: 80, ours: 30)),
          contains('more than the ticket amount'));
      // A date change with no fare difference is fine.
      expect(ticketChangeProblem(c(fare: 0, pen: 500, k: TicketChangeKind.dateChange)),
          isNull);
      expect(
          ticketChangeProblem(
              c(k: TicketChangeKind.reissue, date: '15/01/2027')),
          contains('year-month-day'));
    });

    test('stored on the booking by its own writer only; rubbish is dropped',
        () {
      final b = ConfirmedBooking.fromMap('MF-BKG-1', {
        'customerName': 'Ali',
        'ticketChanges': [
          _refund.toMap(),
          'nonsense',
          {'kind': 'refund'},
          _dateChange.toMap(),
        ],
      });
      expect(b.ticketChanges.map((c) => c.id), ['r1', 'd1']);
      expect(b.ticketChanges.last.newDate, '2027-01-15');
      expect(b.ticketChanges.last.isSettled, isTrue);
      expect(b.toMap().containsKey('ticketChanges'), isFalse);
      expect(b.copyWith(notes: 'x').ticketChanges, hasLength(2));
      expect(bookingHasTickets(b), isTrue);
      expect(
          bookingHasTickets(_b('n', 'c', [const BookingComponent(id: 'c1', kind: 'hotel')])),
          isFalse);
      expect(bookingHasTickets(_b('n', 'c', [_flight('c1')])), isTrue);
    });

    test('adding, marking done and removing against the stored list', () {
      final added = applyTicketChange(const [_dateChange], add: _refund);
      expect(added.refusal, isNull);
      expect(added.next.map((c) => c.id), ['d1', 'r1']);
      expect(
          applyTicketChange(const [],
                  add: const TicketChange(
                      id: 'x', kind: TicketChangeKind.refund, passenger: ''))
              .refusal,
          contains('passenger name'));
      final done = applyTicketChange(const [_refund],
          settleId: 'r1', by: 'ops@example.test', at: '2026-12-09T10:00:00Z');
      expect(done.next.single.isSettled, isTrue);
      expect(done.next.single.settledBy, 'ops@example.test');
      expect(done.next.single.farePkr, 185000);
      expect(applyTicketChange(done.next, settleId: 'r1').refusal,
          'This entry is already marked done. Nothing was saved.');
      expect(applyTicketChange(done.next, removeId: 'r1').refusal,
          contains('stays on the record'));
      expect(applyTicketChange(const [_refund], removeId: 'r1').next, isEmpty);
      expect(applyTicketChange(const [_refund], removeId: 'gone').refusal,
          contains('no longer on the booking'));
    });
  });

  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1280.0]) {
      testWidgets(
          'the panel at W ${w.toInt()}${dark ? ' at night' : ''}: each entry, '
          'the totals, and marking a refund paid', (t) async {
        final writer = _FakeWriter();
        await _pump(
            t,
            TicketChangesPanel(
                booking: _b('MF-BKG-1', 'Ali', [_flight('c1')],
                    changes: const [_refund, _dateChange]),
                canManage: true),
            width: w,
            dark: dark,
            overrides: [ticketChangeWriterProvider.overrideWithValue(writer)]);
        expect(t.takeException(), isNull);
        expect(find.text('TICKET REFUNDS AND CHANGES (2)'), findsOneWidget);
        expect(find.text('Refund · Ali Raza 065-1234567890'), findsOneWidget);
        expect(
            find.text('Ticket amount PKR 185,000 · airline penalty PKR 25,000 '
                '· our charge PKR 5,000'),
            findsOneWidget);
        expect(find.text('Refunds to pay PKR 155,000'), findsOneWidget);
        expect(find.text('To collect PKR 0'), findsOneWidget);
        expect(find.textContaining('new travel date 2027-01-15'), findsOneWidget);
        // Each entry carries its own files: a refund as a refund, a
        // date change as an adjustment.
        expect(find.byKey(const ValueKey('documents-refund-MF-BKG-1-r1')),
            findsOneWidget);
        expect(find.byKey(const ValueKey('documents-adjustment-MF-BKG-1-d1')),
            findsOneWidget);
        // The collected date change has no buttons left.
        expect(find.byKey(const ValueKey('ticket-change-settle-d1')), findsNothing);
        await t.tap(find.byKey(const ValueKey('ticket-change-settle-r1')));
        await _settle(t);
        expect(writer.calls, ['settle MF-BKG-1 r1']);
        expect(find.text('Refund paid, saved'), findsOneWidget);
      });
    }
  }

  testWidgets('a view-only login reads the entries and changes nothing',
      (t) async {
    await _pump(
        t,
        TicketChangesPanel(
            booking: _b('MF-BKG-1', 'Ali', [_flight('c1')], changes: const [_refund]),
            canManage: false),
        overrides: [ticketChangeWriterProvider.overrideWithValue(_FakeWriter())]);
    expect(find.byKey(const ValueKey('ticket-change-add')), findsNothing);
    expect(find.byKey(const ValueKey('ticket-change-settle-r1')), findsNothing);
    expect(find.text('Refund · Ali Raza 065-1234567890'), findsOneWidget);
  });

  testWidgets('recording a refund: the result is shown before it is saved',
      (t) async {
    final writer = _FakeWriter();
    await _pump(
        t,
        TicketChangeEditor(
            booking: _b('MF-BKG-1', 'Ali', [_flight('c1'), _flight('c2')])),
        overrides: [ticketChangeWriterProvider.overrideWithValue(writer)]);
    expect(find.byKey(const ValueKey('ticket-change-ticket')), findsOneWidget);
    expect(find.byKey(const ValueKey('ticket-change-new-date')), findsNothing);
    await t.tap(find.byKey(const ValueKey('ticket-change-save')));
    await _settle(t);
    expect(find.text('Write the passenger name or the ticket number.'),
        findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('ticket-change-passenger')), 'Ali Raza');
    await t.enterText(find.byKey(const ValueKey('ticket-change-fare')), '185,000');
    await t.enterText(find.byKey(const ValueKey('ticket-change-penalty')), '25000');
    await t.enterText(find.byKey(const ValueKey('ticket-change-charge')), '5000');
    await _settle(t);
    expect(
        find.text('Return to customer PKR 155,000 · airline refunds us '
            'PKR 160,000'),
        findsOneWidget);
    writer.fail = const BookingSaveRefused(
        'Booking MF-BKG-1 no longer exists. Nothing was saved.');
    await t.tap(find.byKey(const ValueKey('ticket-change-save')));
    await _settle(t);
    expect(find.text('Booking MF-BKG-1 no longer exists. Nothing was saved.'),
        findsOneWidget);
    writer.fail = null;
    await t.tap(find.byKey(const ValueKey('ticket-change-save')));
    await _settle(t);
    expect(writer.calls, ['add MF-BKG-1']);
    final c = writer.added!;
    expect(c.kind, TicketChangeKind.refund);
    expect(c.componentId, 'c1');
    expect(c.passenger, 'Ali Raza');
    expect([c.farePkr, c.airlinePenaltyPkr, c.ourChargePkr], [185000, 25000, 5000]);
  });
}
