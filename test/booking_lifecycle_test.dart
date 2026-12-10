// ONE booking, all the way through, across every part of the module.
//
// Every other rig here tests one piece against fixtures. That leaves
// the seams untested, and the seams are where a CRM breaks: the
// component the desk adds has to produce the tasks the checklist
// counts, whose due dates have to move when the flight moves, whose
// overdue state has to reach the tile, the report, the calendar and
// the alert tier — all four of which compute it separately unless
// somebody made sure they do not.
//
// So this drives ONE Umrah booking from a website lead to a cancelled
// refund, asserting at each step what the operator would see:
//
//   lead → convert → add flight, two hotels, a visa → checklist and
//   deadlines appear → work is done → travel-ready → travels →
//   completes.  And then the unhappy path: the same booking cancelled
//   with money owed back, and where it must still show up.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/booking_calendar.dart';
import 'package:mavensfly/features/admin/booking_documents.dart';
import 'package:mavensfly/features/admin/booking_reports.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';

final day0 = DateTime.utc(2026, 8, 22, 9);
DateTime at(int days, [int hour = 9]) =>
    DateTime.utc(2026, 8, 22, hour).add(Duration(days: days));

final lead = Lead(
  id: 'lead-991',
  kind: LeadKind.inquiry,
  name: 'Ayesha Khan',
  phone: '03001234567',
  summary: 'Umrah for 4, December, 5-star both cities',
  dept: Department.umrah.id,
  status: LeadStatus.won,
  createdAt: day0,
  raw: const {
    'email': 'ayesha@example.com',
    'service': 'Umrah Package',
    'valuePkr': 1600000,
    'assignedTo': 'zeeshan@mavensfly.dev',
    'requestRef': 'MF-REQ-260822-0044',
  },
);

/// Adds a component the way the detail dialog does: the component, its
/// checklist, and the due dates re-derived from the whole booking.
ConfirmedBooking withComponent(ConfirmedBooking b, BookingComponent c) {
  final next = b.copyWith(
    components: [...b.components, c],
    tasks: [
      ...b.tasks,
      ...tasksForComponent(c, createdAt: b.createdAt ?? day0),
    ],
  );
  return next
      .copyWith(
          tasks: recomputeDueDates(next.tasks, next.components,
              createdAt: next.createdAt ?? day0))
      .rollUp(now: day0);
}

ConfirmedBooking done(ConfirmedBooking b, String code) => b.copyWith(
      tasks: [
        for (final t in b.tasks)
          if (t.code == code)
            t.copyWith(state: TaskState.done, doneAt: day0)
          else
            t,
      ],
    );

void main() {
  // ── 1. The lead becomes a booking ────────────────────────────────
  late ConfirmedBooking b;

  test('1 · converting the lead keeps the customer and the reference',
      () {
    b = bookingFromLead(lead,
        serviceKind: 'umrah', number: 'MF-BKG-260822-0001', now: day0);
    expect(b.customerName, 'Ayesha Khan');
    expect(b.phone, '03001234567');
    expect(b.dept, Department.umrah.id);
    expect(b.assignedTo, 'zeeshan@mavensfly.dev');
    expect(b.leadId, 'lead-991');
    expect(b.requestRef, 'MF-REQ-260822-0044',
        reason: 'minting a new one puts a second row in the Central '
            'Leads register for one customer');
    expect(b.stage, BookingStage.confirmed);
  });

  test('2 · and posts nothing to the ledger', () {
    // The whole reason confirmedBookings is a projection of the
    // invoice: autoPost dedupes on (refNo, voucher), so a second
    // reference for one sale does not collide — it doubles the revenue.
    expect(b.invoiceNumber, isEmpty);
    expect(b.toMap().containsKey('sellPkr'), isFalse);
    expect(b.toMap().containsKey('costPkr'), isFalse);
  });

  // ── 2. The desk records what was actually bought ─────────────────
  test('3 · four services bring four checklists and their deadlines',
      () {
    b = withComponent(
        b.copyWith(components: const []), // the placeholder leg goes
        BookingComponent(
          id: 'f1',
          kind: 'flight',
          status: ComponentStatus.confirmed,
          supplierRef: 'XKPQ7Z',
          supplierName: 'Saudia',
          startAt: at(40, 22),
          endAt: at(54, 6),
          pax: 4,
          costPkr: 900000,
          sellPkr: 1080000,
          deadlines: [
            BookingDeadline(kind: DeadlineKind.ticketing, at: at(3, 18)),
          ],
          fields: const {
            'airline': 'Saudia', 'flightNo': 'SV-733',
            'from': 'Lahore', 'to': 'Jeddah',
          },
        ));
    b = withComponent(
        b,
        BookingComponent(
          id: 'h1',
          kind: 'hotel',
          status: ComponentStatus.confirmed,
          supplierRef: 'SW-88213',
          supplierName: 'Swissotel Al Maqam',
          startAt: at(41),
          endAt: at(46),
          tzLabel: 'AST',
          pax: 4,
          costPkr: 320000,
          sellPkr: 400000,
          deadlines: [
            BookingDeadline(
                kind: DeadlineKind.freeCancel, at: at(30), tzLabel: 'AST'),
          ],
          fields: const {'hotelName': 'Swissotel Al Maqam',
            'city': 'Makkah'},
        ));
    b = withComponent(
        b,
        BookingComponent(
          id: 'h2',
          kind: 'hotel',
          status: ComponentStatus.requested,
          startAt: at(46),
          endAt: at(53),
          pax: 4,
          costPkr: 210000,
          sellPkr: 260000,
          fields: const {'hotelName': 'Anwar Al Madinah',
            'city': 'Madinah'},
        ));
    b = withComponent(
        b,
        BookingComponent(
          id: 'v1',
          kind: 'visa',
          status: ComponentStatus.requested,
          startAt: at(5),
          pax: 4,
          costPkr: 60000,
          sellPkr: 80000,
          deadlines: [
            BookingDeadline(kind: DeadlineKind.visaSubmit, at: at(6)),
          ],
        ));

    expect(b.components.length, 4);
    // Every service's checklist, none of anybody else's.
    for (final kind in ['flight', 'hotel', 'visa', 'umrah']) {
      final want = kind == 'umrah'
          ? 0
          : bookingSpecFor(kind).tasks.length *
              b.components.where((c) => c.kind == kind).length;
      final got = b.tasks
          .where((t) =>
              b.components
                  .firstWhere((c) => c.id == t.componentId,
                      orElse: () => const BookingComponent(
                          id: '', kind: 'none'))
                  .kind ==
              kind)
          .length;
      expect(got, want, reason: kind);
    }
  });

  test('4 · the money is the sum of the legs, and the margin is real',
      () {
    expect(b.costPkr, 900000 + 320000 + 210000 + 60000);
    expect(b.sellPkr, 1080000 + 400000 + 260000 + 80000);
    expect(b.marginPkr, 330000);
  });

  test('5 · travel dates roll up from the components, never typed', () {
    expect(b.travelStartAt, at(40, 22),
        reason: 'the flight, not the visa: filing an application six '
            'weeks out is not travelling, and counting it would put '
            'this booking on "Departing today" on submission day');
    expect(b.travelEndAt, at(54, 6));
    expect(b.nextDeadlineAt, isNotNull);
    expect(b.nextDeadlineAt!.isBefore(at(3, 18)), isTrue,
        reason: 'a passport is wanted a week before the visa goes in, '
            'and the visa goes in six days from now — so that task is '
            'already late, and an overdue task is still the next thing '
            'to do');
  });

  // ── 3. What the desk is shown ─────────────────────────────────────
  test('6 · it is not travel-ready, and says exactly why', () {
    expect(b.isTravelReady, isFalse);
    expect(b.unconfirmed.map((c) => c.id), ['h2', 'v1']);
    expect(b.blockers, isNotEmpty);
  });

  test('7 · it lands on the attention tile, loudly', () {
    // Critical rather than high: the passport task is already overdue,
    // and overdue blocking work outranks a deadline three days out.
    expect(b.tierAt(day0), AlertTier.critical);
    expect(b.overdueTasks(day0), isNotEmpty);
    expect(applyLens([b], BookingLens.attention, day0), [b]);
    expect(applyLens([b], BookingLens.unconfirmed, day0), [b]);
    expect(applyLens([b], BookingLens.ready, day0), isEmpty);
    expect(applyLens([b], BookingLens.departingToday, day0), isEmpty);
  });

  test('8 · and on the day before the limit it is critical', () {
    expect(b.tierAt(at(3, 6)), AlertTier.critical);
  });

  test('9 · it appears in the reports that describe it, and no others',
      () {
    List<String> ids(String report) => [
          for (final r in buildBookingReport(
                  bookingReportById(report)!, [b], day0)
              .rows)
            r.first,
        ];
    expect(ids('all'), [b.number]);
    expect(ids('pending'), [b.number]);
    expect(ids('unconfirmed'), [b.number]);
    expect(ids('ttl'), [b.number]);
    expect(ids('freecancel'), [b.number]);
    expect(ids('visa'), [b.number]);
    expect(ids('nopaper'), [b.number], reason: 'no invoice raised yet');
    expect(ids('overdue'), [b.number]);
    expect(ids('refunds'), isEmpty);
    expect(ids('cancelled'), isEmpty);
    expect(ids('completed'), isEmpty);
    // Departing in forty days is not "upcoming travel", and the visa
    // going in next week does not make it so.
    expect(ids('upcoming'), isEmpty);
    expect(ids('departures'), isEmpty);
  });

  test('10 · the per-service reports split it by leg', () {
    final hotels =
        buildBookingReport(bookingReportById('svc_hotel')!, [b], day0);
    expect(hotels.rows.length, 2);
    expect(hotels.headers, contains('Check-in'));
    final flights =
        buildBookingReport(bookingReportById('svc_flight')!, [b], day0);
    expect(flights.rows.single[flights.headers.indexOf('Airline')],
        'Saudia');
  });

  test('11 · the calendar shows every leg on its own day', () {
    final events = calendarEvents([b], day0);
    final starts = events
        .where((e) => e.kind == BookingEventKind.serviceStart)
        .length;
    final ends =
        events.where((e) => e.kind == BookingEventKind.serviceEnd).length;
    expect(starts, 4);
    expect(ends, 3, reason: 'a visa has no end date');
    expect(
        events.where((e) => e.kind == BookingEventKind.deadline).length, 3);
    expect(events.map((e) => e.day).toSet().length, greaterThan(5),
        reason: 'drawn on one day this booking would hide six weeks');
  });

  test('12 · the paperwork it needs comes from its four services', () {
    final missing = missingDocuments(b, const []);
    expect(missing.any((s) => s.contains('Passport')), isTrue);
    expect(missing.any((s) => s.contains('Photograph')), isTrue,
        reason: 'the visa leg asks for it');
    // Two hotels, two vouchers.
    expect(
        docSlots(b, const [])
            .where((s) => s.slot.key == 'voucher')
            .length,
        2);
  });

  // ── 4. The work gets done ─────────────────────────────────────────
  test('13 · confirming the suppliers clears the unconfirmed list', () {
    b = b.copyWith(components: [
      for (final c in b.components)
        if (c.id == 'h2')
          c.copyWith(
              status: ComponentStatus.confirmed, supplierRef: 'AAM-5521')
        else if (c.id == 'v1')
          c.copyWith(
              status: ComponentStatus.confirmed, supplierRef: 'KSA-77120')
        else
          c,
    ]).rollUp(now: day0);
    expect(b.unconfirmed, isEmpty);
    expect(b.unprovenConfirmations, isEmpty);
    expect(b.isTravelReady, isFalse,
        reason: 'blocking work is still open — readiness is not just '
            'the suppliers');
  });

  test('14 · closing every blocking task makes it travel-ready', () {
    for (final t in [...b.tasks]) {
      if (t.blocking) b = done(b, t.code);
    }
    expect(b.blockers, isEmpty);
    expect(b.isTravelReady, isTrue);
    expect(applyLens([b], BookingLens.ready, day0), [b]);
    expect(b.completion, lessThan(1),
        reason: 'non-blocking work is still open, and the percentage is '
            'decoration — the blockers are the answer');
  });

  test('15 · an invoice takes it off the "no invoice" report', () {
    b = b.copyWith(invoiceNumber: 'MF-INV-260822-0007');
    expect(
        buildBookingReport(bookingReportById('nopaper')!, [b], day0).rows,
        isEmpty);
    expect(applyLens([b], BookingLens.unpaid, day0), isEmpty);
  });

  test('16 · and the margin report prefers what the ledger says', () {
    final t = buildBookingReport(
        bookingReportById('margin')!, [b], day0,
        invoiceTotals: {'MF-INV-260822-0007': 1900000},
        invoicePaid: {'MF-INV-260822-0007': 1900000});
    final row = t.rows.single;
    expect(row[t.headers.indexOf('Selling')], '1900000',
        reason: 'the invoice is the document the customer was sent');
    expect(row[t.headers.indexOf('Outstanding')], '0');
  });

  // ── 5. It travels ─────────────────────────────────────────────────
  test('17 · on the day, it is on the departing tile', () {
    final travelDay = b.travelStartAt!;
    expect(applyLens([b], BookingLens.departingToday, travelDay), [b]);
    expect(b.daysToTravel(travelDay), 0);
  });

  test('18 · travelled is still live — the return leg has not flown',
      () {
    final back = b.copyWith(stage: BookingStage.travelled);
    expect(back.stage.alertsLive, isTrue,
        reason: 'close-out work is still work; only completed, on hold '
            'and cancelled go quiet');
    expect(
        buildBookingReport(bookingReportById('completed')!, [back], day0)
            .rows
            .length,
        1);
  });

  test('19 · completed and on hold leave the live views quietly', () {
    for (final stage in [BookingStage.completed, BookingStage.onHold]) {
      final gone = b.copyWith(stage: stage);
      expect(gone.stage.alertsLive, isFalse,
          reason: 'a finished booking that keeps raising alerts teaches '
              'the desk that the whole feed is stale');
      expect(gone.tierAt(day0), AlertTier.none);
      expect(calendarEvents([gone], day0), isEmpty);
      expect(applyLens([gone], BookingLens.attention, day0), isEmpty);
    }
  });

  // ── 6. The unhappy path ───────────────────────────────────────────
  test('20 · cancelling records the money, not just the state', () {
    final cancelled = b.copyWith(
      stage: BookingStage.cancelled,
      cancellation: BookingCancellation(
        at: day0,
        by: 'zeeshan@mavensfly.dev',
        reason: 'Visa refused',
        penaltyPkr: 140000,
        refundDuePkr: 460000,
      ),
    );
    expect(cancelled.cancellation.refundOutstanding, isTrue);
    // The one list a cancelled booking stays on.
    expect(applyLens([cancelled], BookingLens.refundOwed, day0),
        [cancelled]);
    expect(
        buildBookingReport(
                bookingReportById('refunds')!, [cancelled], day0)
            .rows
            .single
            .last,
        '460000');
    // And off every live one.
    expect(applyLens([cancelled], BookingLens.attention, day0), isEmpty);
    expect(calendarEvents([cancelled], day0), isEmpty);
    expect(
        buildBookingReport(bookingReportById('margin')!, [cancelled], day0)
            .rows,
        isEmpty);
  });

  test('21 · and paying the refund closes it', () {
    final settled = b.copyWith(
      stage: BookingStage.cancelled,
      cancellation: BookingCancellation(
        at: day0,
        refundDuePkr: 460000,
        refundPaidAt: day0.add(const Duration(days: 2)),
      ),
    );
    expect(settled.cancellation.refundOutstanding, isFalse);
    expect(applyLens([settled], BookingLens.refundOwed, day0), isEmpty);
    // Cancelled is not deleted: it is still on the cancelled report,
    // with the penalty and the refund position.
    expect(
        buildBookingReport(
                bookingReportById('cancelled')!, [settled], day0)
            .rows
            .length,
        1);
  });

  // ── 7. The document survives everything above ─────────────────────
  test('22 · the whole booking round-trips through Firestore', () {
    final back = ConfirmedBooking.fromMap(b.number, b.toMap());
    expect(back.number, b.number);
    expect(back.components.length, b.components.length);
    expect(back.tasks.length, b.tasks.length);
    expect(back.travelStartAt, b.travelStartAt);
    expect(back.components.first.deadlines.first.kind,
        b.components.first.deadlines.first.kind);
    expect(back.components
        .firstWhere((c) => c.id == 'h1')
        .deadlines
        .first
        .tzLabel,
        'AST',
        reason: 'the clock a deadline was quoted in is load-bearing');
    expect(back.isTravelReady, b.isTravelReady);
    expect(back.sellPkr, b.sellPkr);
    // What it cost is kept by the server, not on the booking.
    expect(back.costPkr, 0);
  });
}
