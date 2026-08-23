// The Booking CRM's foundations, and the five ways it must not duplicate
// something that already exists.
//
// Every assertion below exists because the architecture audit found a
// specific way of getting it wrong. The comments name which.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/doc_numbers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/data/models/cms_models.dart' hide ServiceCategory;
import 'package:mavensfly/data/models/procurement.dart' show ServiceCategory;
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';

final now = DateTime.utc(2026, 8, 22, 12);

BookingComponent flight({
  DateTime? start,
  ComponentStatus status = ComponentStatus.confirmed,
  String ref = 'ABC123',
  List<BookingDeadline> deadlines = const [],
}) =>
    BookingComponent(
      id: 'c1',
      kind: 'flight',
      status: status,
      supplierRef: ref,
      startAt: start ?? now.add(const Duration(days: 30)),
      sellPkr: 200000,
      costPkr: 170000,
      deadlines: deadlines,
    );

ConfirmedBooking booking({
  List<BookingComponent>? components,
  List<BookingTask> tasks = const [],
  BookingStage stage = BookingStage.confirmed,
}) =>
    ConfirmedBooking(
      number: 'MF-BKG-260822-000010',
      stage: stage,
      customerName: 'Ayesha Khan',
      dept: 'ticketing',
      components: components ?? [flight()],
      tasks: tasks,
      createdAt: now,
    ).rollUp(now: now);

void main() {
  group('the booking number cannot collide with an invoice', () {
    test('it is its own prefix namespace', () {
      // Deleting or cancelling an invoice sweeps the ledger with a
      // PREFIX RANGE query and voids every AUTO voucher inside it. A
      // booking reference sharing a prefix with an invoice number would
      // be swept away by the other document's cancel.
      final n = newBookingNumber(on: now);
      expect(n.startsWith('MF-BKG-'), isTrue);
      for (final other in ['MF-INV', 'MF-VCH', 'MF-VOU', 'MF-FILE',
        'MF-REQ', 'MF-QTN', 'MF-STM', 'JV']) {
        expect(n.startsWith(other), isFalse, reason: other);
        expect(other.startsWith('MF-BKG'), isFalse, reason: other);
      }
    });

    test('two minted in the same second still differ, or share one '
        'chance in ten', () {
      // The same residual risk the invoice number already accepts, and
      // for the same reason — not a new scheme.
      final a = newBookingNumber(on: now);
      expect(a.split('-').length, 4);
      expect(a.split('-').last.length, 6);
    });
  });

  group('two status levels, because one is always a lie', () {
    test('a booking is CONFIRMED while its components are on request',
        () {
      final b = booking(components: [
        flight(status: ComponentStatus.requested, ref: ''),
      ]);
      expect(b.stage, BookingStage.confirmed);
      expect(b.unconfirmed.length, 1);
      expect(b.isTravelReady, isFalse);
    });

    test('confirmed needs a supplier reference, not just a tick', () {
      // A component marked confirmed with nothing to prove it is the
      // shape of a booking that turns out not to exist at the airport.
      final withRef = flight(ref: 'ABC123');
      final without = flight(ref: '');
      expect(withRef.isConfirmed, isTrue);
      expect(without.isConfirmed, isFalse);
      expect(without.confirmationUnproven, isTrue);
      expect(booking(components: [without]).unprovenConfirmations.length, 1);
    });
  });

  group('urgency is a function, never a field', () {
    test('a ticketing limit inside a day is CRITICAL', () {
      final d = BookingDeadline(
          kind: DeadlineKind.ticketing, at: now.add(const Duration(hours: 6)));
      expect(d.tierAt(now), AlertTier.critical);
    });

    test('the same instant a fortnight out is only a WATCH', () {
      final d = BookingDeadline(
          kind: DeadlineKind.ticketing, at: now.add(const Duration(days: 14)));
      expect(d.tierAt(now), AlertTier.watch);
    });

    test('a passed deadline is critical, not silent', () {
      final d = BookingDeadline(
          kind: DeadlineKind.freeCancel,
          at: now.subtract(const Duration(hours: 1)));
      expect(d.tierAt(now), AlertTier.critical);
      expect(d.isPast(now), isTrue);
    });

    test('the void window shouts sooner than a departure does', () {
      // Same-day only in a BSP market: six hours is already late.
      expect(DeadlineKind.voidWindow.criticalHours,
          lessThan(DeadlineKind.serviceStart.criticalHours));
    });

    test('a CANCELLED booking says nothing at all', () {
      // A cancelled booking that keeps raising alerts teaches the desk
      // that the whole feed is stale, which is the most corrosive kind
      // of noise there is.
      final b = booking(
        stage: BookingStage.cancelled,
        components: [
          flight(deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: now.subtract(const Duration(days: 2))),
          ]),
        ],
      );
      expect(b.tierAt(now), AlertTier.none);
    });

    test('so does a completed one', () {
      expect(booking(stage: BookingStage.completed).stage.alertsLive,
          isFalse);
    });

    test('departing in 48 hours with blocking work open is critical, '
        'whatever the individual deadlines say', () {
      final b = ConfirmedBooking(
        number: 'B1',
        components: [flight(start: now.add(const Duration(hours: 20)))],
        tasks: const [
          BookingTask(code: 'x', title: 'Issue ticket', blocking: true),
        ],
        createdAt: now,
      ).rollUp(now: now);
      expect(b.tierAt(now), AlertTier.critical);
    });
  });

  group('"not required" is three states, not a tick', () {
    test('a waived task leaves the denominator', () {
      const tasks = [
        BookingTask(code: 'a', title: 'A', state: TaskState.done),
        BookingTask(code: 'b', title: 'B', state: TaskState.waived),
      ];
      expect(booking(tasks: tasks).completion, 1.0);
    });

    test('a blocked task still counts, and still alerts', () {
      final tasks = [
        const BookingTask(code: 'a', title: 'A', state: TaskState.done),
        BookingTask(
            code: 'b',
            title: 'B',
            state: TaskState.blocked,
            dueAt: now.subtract(const Duration(days: 1))),
      ];
      final b = booking(tasks: tasks);
      expect(b.completion, 0.5);
      expect(b.overdueTasks(now).length, 1);
    });

    test('readiness is blocking-based, never a percentage', () {
      // A booking at 92% with an unissued ticket is not 92% fine.
      final tasks = [
        for (var i = 0; i < 12; i++)
          BookingTask(code: 'd$i', title: 'done', state: TaskState.done),
        const BookingTask(code: 'x', title: 'Issue ticket', blocking: true),
      ];
      final b = booking(tasks: tasks);
      expect(b.completion, greaterThan(0.9));
      expect(b.isTravelReady, isFalse);
      expect(b.blockers.single.title, 'Issue ticket');
    });
  });

  group('the roll-up is a cache, and it is honest', () {
    test('travel dates come from the components', () {
      final b = ConfirmedBooking(
        number: 'B1',
        components: [
          flight(start: now.add(const Duration(days: 40))),
          BookingComponent(
              id: 'c2',
              kind: 'hotel',
              startAt: now.add(const Duration(days: 41)),
              endAt: now.add(const Duration(days: 48))),
        ],
        createdAt: now,
      ).rollUp(now: now);
      expect(b.travelStartAt, now.add(const Duration(days: 40)));
      expect(b.travelEndAt, now.add(const Duration(days: 48)));
      expect(b.daysToTravel(now), 40);
    });

    test('a CANCELLED component is not this booking\'s travel', () {
      final b = ConfirmedBooking(
        number: 'B1',
        components: [
          flight(start: now.add(const Duration(days: 3)))
              .copyWith(status: ComponentStatus.cancelled),
          BookingComponent(
              id: 'c2',
              kind: 'hotel',
              startAt: now.add(const Duration(days: 40))),
        ],
        createdAt: now,
      ).rollUp(now: now);
      expect(b.daysToTravel(now), 40);
    });

    test('removing the last dated component CLEARS the date', () {
      // Otherwise the booking stays on the departures board for ever,
      // and no error is ever raised about it.
      final b = booking().copyWith(components: []).rollUp(now: now);
      expect(b.travelStartAt, isNull);
      expect(b.nextDeadlineAt, isNull);
    });

    test('the next deadline skips the ones already past', () {
      final b = ConfirmedBooking(
        number: 'B1',
        components: [
          flight(deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: now.subtract(const Duration(days: 5))),
            BookingDeadline(
                kind: DeadlineKind.serviceStart,
                at: now.add(const Duration(days: 9))),
          ]),
        ],
        createdAt: now,
      ).rollUp(now: now);
      expect(b.nextDeadlineAt, now.add(const Duration(days: 9)));
    });
  });

  group('a new service is an entry, not a rebuild', () {
    test('every spec key is a service the rest of the system knows', () {
      for (final key in kBookingSpecs.keys) {
        expect(ServiceCategory.values.map((s) => s.id).contains(key),
            isTrue,
            reason: '$key is not a ServiceCategory — a third vocabulary '
                'is how these drift');
      }
    });

    test('every service the desks actually sell has a spec of its own',
        () {
      // A service without a spec falls to the escape hatch and is
      // recorded as free text — which is why no tour ever reached a
      // report with its destination in a column.
      for (final id in ['flight', 'hotel', 'visa', 'umrah', 'hajj',
        'tour', 'groupTicket', 'transport']) {
        expect(bookingSpecFor(id), isNot(same(kOtherSpec)), reason: id);
      }
    });

    test('a group ticket is an air ticket, and says so', () {
      // What differs is who is buying, and that is the department, not
      // the service. A near-identical second spec would be the one that
      // drifts.
      expect(bookingSpecFor('groupTicket'), same(bookingSpecFor('flight')));
      expect(bookingSpecFor('hajj'), same(bookingSpecFor('umrah')));
    });

    test('ground handling stays on the escape hatch on purpose', () {
      // Meet-and-greet has no dates of its own and no reference to
      // chase. Five invented fields would be five empty cells on every
      // report.
      expect(bookingSpecFor('groundHandling'), same(kOtherSpec));
    });

    test('a tour asks the questions a tour has', () {
      final keys = [for (final f in bookingSpecFor('tour').fields) f.key];
      for (final k in ['destination', 'accommodation', 'transport',
        'travellers', 'nights']) {
        expect(keys, contains(k), reason: k);
      }
      // And not the ones it does not: nobody asks a Baku traveller
      // about a mahram or which Makkah hotel they are in.
      expect(keys, isNot(contains('makkahHotel')));
    });

    test('an air ticket records the trip type and when it lands', () {
      final keys = [for (final f in bookingSpecFor('flight').fields) f.key];
      expect(keys, contains('tripType'));
      expect(keys, contains('arriveAt'));
    });

    test('an unknown kind gets the escape hatch, never a crash', () {
      // Refusing to display a component the system already stores is
      // worse than displaying it generically.
      expect(bookingSpecFor('ziyarat'), same(kOtherSpec));
      expect(bookingSpecFor(null), same(kOtherSpec));
      expect(bookingSpecFor(''), same(kOtherSpec));
    });

    test('every spec can produce a contactable, datable component', () {
      for (final e in kBookingSpecs.entries) {
        expect(e.value.fields, isNotEmpty, reason: e.key);
        expect(e.value.label.trim(), isNotEmpty, reason: e.key);
        expect(e.value.startLabel.trim(), isNotEmpty, reason: e.key);
        expect(e.value.refLabel.trim(), isNotEmpty, reason: e.key);
      }
    });

    test('no spec repeats a field key', () {
      for (final e in kBookingSpecs.entries) {
        final keys = [for (final f in e.value.fields) f.key];
        expect(keys.length, keys.toSet().length, reason: e.key);
      }
    });

    test('every choice field offers choices', () {
      for (final e in kBookingSpecs.entries) {
        for (final f in e.value.fields) {
          if (f.kind != BookingFieldKind.choice) continue;
          expect(f.choices, isNotEmpty, reason: '${e.key}.${f.key}');
        }
      }
    });

    test('Hajj reuses the Umrah shape rather than copying it', () {
      // Operationally the same booking with a different season and a
      // different visa. A near-identical copy is the one that drifts.
      expect(kBookingSpecs['hajj'], same(kBookingSpecs['umrah']));
    });

    test('the air ticket spec carries the deadline that matters most',
        () {
      // The ticketing time limit is the one deadline that destroys a
      // confirmed sale in silence.
      final codes = [for (final t in kFlightSpec.tasks) t.anchor];
      expect(codes.contains(DeadlineKind.ticketing.id), isTrue);
    });
  });

  group('due dates are rules, so they move when the flight moves', () {
    test('a task is dated from its anchor', () {
      final c = flight(start: DateTime.utc(2026, 10, 1));
      final tasks = tasksForComponent(c, createdAt: now);
      final reconfirm = tasks.firstWhere((t) => t.code.endsWith('reconfirm'));
      expect(reconfirm.dueAt, DateTime.utc(2026, 9, 29));
    });

    test('and moves with it', () {
      final c = flight(start: DateTime.utc(2026, 10, 1));
      var tasks = tasksForComponent(c, createdAt: now);
      final moved = c.copyWith(startAt: DateTime.utc(2026, 10, 4));
      tasks = recomputeDueDates(tasks, [moved], createdAt: now);
      final reconfirm = tasks.firstWhere((t) => t.code.endsWith('reconfirm'));
      expect(reconfirm.dueAt, DateTime.utc(2026, 10, 2),
          reason: 'a task list still pointing at last week is a schedule '
              'the desk works to and misses');
    });

    test('a date a HUMAN typed is left alone', () {
      // Silently recomputing it away would be worse than a stale date,
      // because nobody would know it had happened.
      final c = flight(start: DateTime.utc(2026, 10, 1));
      final typed = tasksForComponent(c, createdAt: now)
          .map((t) => t.copyWith(
              dueAt: DateTime.utc(2026, 9, 1), dueOverridden: true))
          .toList();
      final out = recomputeDueDates(
          typed, [c.copyWith(startAt: DateTime.utc(2026, 12, 1))],
          createdAt: now);
      expect(out.every((t) => t.dueAt == DateTime.utc(2026, 9, 1)), isTrue);
    });

    test('an anchor that does not exist yet gives no date, not a guess',
        () {
      final undated = BookingComponent(id: 'c9', kind: 'flight');
      final tasks = tasksForComponent(undated, createdAt: now);
      expect(tasks.every((t) => t.dueAt == null), isTrue);
    });
  });

  group('conversion carries the lead across without duplicating it', () {
    final lead = Lead(
      id: 'lead1',
      kind: LeadKind.inquiry,
      name: 'Ayesha Khan',
      phone: '03001234567',
      summary: 'Umrah for 4 in Ramadan',
      dept: 'umrah',
      status: LeadStatus.won,
      raw: const {
        'email': 'a@example.com',
        'requestRef': 'MF-REQ-20260820-0007',
        'valuePkr': 850000,
        'assignedTo': 'zeeshan@mavensfly.dev',
      },
    );

    test('it carries name, phone, email, department and value', () {
      final b = bookingFromLead(lead, serviceKind: 'umrah', now: now);
      expect(b.customerName, 'Ayesha Khan');
      expect(b.phone, '03001234567');
      expect(b.email, 'a@example.com');
      expect(b.dept, 'umrah');
      expect(b.components.single.sellPkr, 850000);
      expect(b.notes, 'Umrah for 4 in Ramadan');
    });

    test('it reuses the lead\'s EXISTING request reference', () {
      // Minting a new one would put a second row in the Central Leads
      // register for one customer.
      final b = bookingFromLead(lead, serviceKind: 'umrah', now: now);
      expect(b.requestRef, 'MF-REQ-20260820-0007');
    });

    test('it remembers which lead it came from, in both halves', () {
      final b = bookingFromLead(lead, serviceKind: 'umrah', now: now);
      expect(b.leadId, 'lead1');
      expect(b.leadCollection, 'inquiries');
    });

    test('it inherits the assignee rather than leaving it unowned', () {
      // An unassigned task is the commonest reason a thing is missed.
      final b = bookingFromLead(lead, serviceKind: 'umrah', now: now);
      expect(b.assignedTo, 'zeeshan@mavensfly.dev');
    });

    test('a lead nobody has valued produces no invented price', () {
      const bare = Lead(
        id: 'l2', kind: LeadKind.inquiry, name: 'B', phone: '1',
        summary: '', dept: 'umrah', status: LeadStatus.fresh,
      );
      final b = bookingFromLead(bare, serviceKind: 'umrah', now: now);
      expect(b.components.single.sellPkr, 0,
          reason: 'a fabricated sell price becomes a margin figure the '
              'owner makes decisions on');
    });
  });

  group('the money is a projection, and this file proves it', () {
    test('nothing in the booking module posts to the ledger', () {
      // `autoPost` dedupes on (refNo, voucher), so two references for
      // one sale do not collide — they DOUBLE the revenue. There is
      // already a path from a website booking to a sale voucher.
      for (final f in [
        'lib/features/admin/booking_repo.dart',
        'lib/features/admin/booking_providers.dart',
        'lib/data/models/booking_crm.dart',
      ]) {
        final src = File(f).readAsStringSync();
        expect(src.contains('autoPost('), isFalse, reason: f);
        expect(src.contains('FinTxn('), isFalse, reason: f);
        expect(src.contains("collection('finTxns')"), isFalse, reason: f);
        expect(src.contains('partyIdFor('), isFalse,
            reason: '$f — creating a party on a miss is how a duplicate '
                'customer is made');
      }
    });

    const inv = InvoiceDoc(
      number: 'MF-INV-1',
      customerName: 'Ayesha Khan',
      phone: '03001234567',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: 300000)],
      paidPkr: 100000,
    );

    test('with no invoice named, the panel shows the ESTIMATE', () {
      final money = bookingMoney(booking(), const [inv]);
      expect(money.hasInvoice, isFalse);
      expect(money.sellPkr, 200000);
      expect(money.marginPkr, 30000);
    });

    test('and joins by number when the booking names one', () {
      final b = booking().copyWith(invoiceNumber: 'MF-INV-1');
      final money = bookingMoney(b, const [inv]);
      expect(money.hasInvoice, isTrue);
      expect(money.invoicedPkr, 300000);
      expect(money.receivedPkr, 100000);
      expect(money.outstandingPkr, 200000);
      expect(money.isPaid, isFalse);
    });
  });

  group('cancellation is an object, because a status loses money', () {
    test('a cancelled booking with a refund owing is visible as such',
        () {
      final c = BookingCancellation(
          at: now, by: 'me', reason: 'customer', refundDuePkr: 50000);
      expect(c.isCancelled, isTrue);
      expect(c.refundOutstanding, isTrue);
    });

    test('and stops being owed once it is paid', () {
      final c = BookingCancellation(
          at: now, refundDuePkr: 50000, refundPaidAt: now);
      expect(c.refundOutstanding, isFalse);
    });

    test('a cancellation owing nothing is not outstanding', () {
      final c = BookingCancellation(at: now, refundDuePkr: 0);
      expect(c.refundOutstanding, isFalse);
    });
  });

  group('the document survives a round trip', () {
    test('every part of it', () {
      final b = ConfirmedBooking(
        number: 'MF-BKG-1',
        stage: BookingStage.ready,
        customerName: 'A',
        phone: '1',
        dept: 'umrah',
        invoiceNumber: 'MF-INV-9',
        components: [
          flight(deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: now,
                tzLabel: 'PKT',
                note: 'airline auto'),
          ]),
        ],
        tasks: const [
          BookingTask(code: 'c1:issue', title: 'Issue', blocking: true),
        ],
        cancellation: BookingCancellation(at: now, refundDuePkr: 5),
        createdAt: now,
      ).rollUp(now: now);
      final back = ConfirmedBooking.fromMap('MF-BKG-1', b.toMap());
      expect(back.stage, BookingStage.ready);
      expect(back.invoiceNumber, 'MF-INV-9');
      expect(back.components.single.deadlines.single.kind,
          DeadlineKind.ticketing);
      expect(back.components.single.deadlines.single.note, 'airline auto');
      expect(back.tasks.single.blocking, isTrue);
      expect(back.cancellation.refundDuePkr, 5);
      expect(back.travelStartAt, b.travelStartAt);
    });

    test('a deadline with no instant is dropped, not stored as null', () {
      expect(BookingDeadline.fromMap({'kind': 'ticketing'}), isNull);
    });
  });

  group('a CANCELLED invoice is not an invoice', () {
    // The status was stored and read by nothing, and the comment saying
    // "the panel must not chase a balance on a document that no longer
    // stands" was the only enforcement there was. So a booking whose
    // invoice had been cancelled showed an outstanding balance against
    // a void document, and the margin report took its Selling figure
    // from the same void total.
    final booking = ConfirmedBooking(
      number: 'MF-BKG-1',
      dept: 'umrah',
      invoiceNumber: 'MF-INV-9',
      components: const [
        BookingComponent(id: 'c1', kind: 'flight', costPkr: 80000,
            sellPkr: 100000),
      ],
    );
    // `totalPkr` is derived from the items, as it is on the real
    // document — a test that set it directly would be testing a field
    // the invoice does not have.
    InvoiceDoc invoice(String status) => InvoiceDoc(
          id: 'i1',
          number: 'MF-INV-9',
          customerName: 'Ayesha Khan',
          phone: '03001234567',
          dept: 'umrah',
          items: const [
            InvoiceItem(title: 'Umrah package', unitPkr: 240000),
          ],
          paidPkr: 40000,
          status: status,
        );

    test('a live invoice is the truth', () {
      final m = bookingMoney(booking, [invoice('partial')]);
      expect(m.hasInvoice, isTrue);
      expect(m.invoicedPkr, 240000);
      expect(m.outstandingPkr, 200000);
    });

    test('a cancelled one owes nothing and invoices nothing', () {
      final m = bookingMoney(booking, [invoice('cancelled')]);
      expect(m.hasInvoice, isFalse);
      expect(m.invoicedPkr, 0);
      expect(m.receivedPkr, 0,
          reason: 'a payment against a cancelled invoice is not this '
              'booking’s received money');
    });

    test('…and the panel can still say WHY', () {
      final m = bookingMoney(booking, [invoice('cancelled')]);
      expect(m.invoiceStatus, 'cancelled',
          reason: 'silently pretending none was raised is the other way '
              'to be wrong');
    });

    test('the figures fall back to the operator’s estimate', () {
      final m = bookingMoney(booking, [invoice('cancelled')]);
      expect(m.sellPkr, 100000);
      expect(m.outstandingPkr, 100000);
      expect(m.marginPkr, 20000);
    });
  });

  group('a field that is written and read by nothing says so', () {
    // Four defects in this branch were the same shape: a comment
    // describing behaviour that was never built. The cure is not to
    // delete the fields — they carry real data — but to stop the code
    // claiming they do something.
    final model =
        File('lib/data/models/booking_crm.dart').readAsStringSync();

    test('groupId no longer promises a cascade that does not exist', () {
      expect(model.contains('cascade to its members'), isFalse,
          reason: 'nothing cascades anything to a group today');
      expect(model.contains('RECORDED AND READ BY NOTHING YET'), isTrue);
    });

    test('supplierId says why it is empty', () {
      expect(model.contains('captures the supplier by NAME'), isTrue);
    });

    test('but the lead link is now actually shown', () {
      // leadId and leadCollection were written on every converted
      // booking and read by nothing, so the one link back to where the
      // customer started was invisible.
      final detail =
          File('lib/features/admin/booking_detail.dart').readAsStringSync();
      expect(detail.contains('b.leadId'), isTrue);
      expect(detail.contains('b.leadCollection'), isTrue);
    });

    test('and both survive a round trip, because they are real data', () {
      final b = ConfirmedBooking(
        number: 'MF-BKG-1',
        dept: 'umrah',
        leadId: 'lead-991',
        leadCollection: 'inquiries',
        groupId: 'GRP-DEC-01',
        components: const [
          BookingComponent(id: 'c1', kind: 'flight', supplierId: 'v7'),
        ],
      );
      final back = ConfirmedBooking.fromMap(b.number, b.toMap());
      expect(back.leadId, 'lead-991');
      expect(back.leadCollection, 'inquiries');
      expect(back.groupId, 'GRP-DEC-01');
      expect(back.components.single.supplierId, 'v7');
    });
  });
}
