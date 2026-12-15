// The morning board, and the two rules that keep it worth opening.
//
//   1. Every tile is ZERO-ABLE. A count that can never reach zero is a
//      report, not a tile — and putting one on the board breaks the
//      clear-the-board habit the others create.
//   2. The tile count and the list it opens are THE SAME FUNCTION.
//      Two implementations of "needs attention" is how a board comes to
//      say 3 and show 5, after which nobody believes either.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/posting_waiting_bookings.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';

final now = DateTime.utc(2026, 8, 22, 9);

ConfirmedBooking b({
  required String number,
  BookingStage stage = BookingStage.confirmed,
  int? departsInDays,
  String kind = 'flight',
  ComponentStatus status = ComponentStatus.confirmed,
  List<BookingTask> tasks = const [],
  String invoice = 'MF-INV-1',
  BookingCancellation cancellation = const BookingCancellation(),
  String dept = 'ticketing',
  String assignedTo = '',
}) =>
    ConfirmedBooking(
      number: number,
      stage: stage,
      dept: dept,
      assignedTo: assignedTo,
      invoiceNumber: invoice,
      components: [
        BookingComponent(
          id: 'c1',
          kind: kind,
          status: status,
          supplierRef: status == ComponentStatus.confirmed ? 'REF1' : '',
          startAt: departsInDays == null
              ? null
              : now.add(Duration(days: departsInDays)),
        ),
      ],
      tasks: tasks,
      cancellation: cancellation,
      createdAt: now,
    ).rollUp(now: now);

void main() {
  _filters();
  group('every tile can reach zero', () {
    test('an empty book shows nothing on every lens', () {
      // The property that makes them tiles rather than reports.
      for (final lens in BookingLens.values) {
        expect(applyLens(const [], lens, now), isEmpty, reason: lens.id);
      }
    });

    test('and a healthy book clears the actionable ones', () {
      // One booking, far away, fully confirmed, invoiced, nothing open.
      final healthy = [b(number: 'B1', departsInDays: 90)];
      for (final lens in [
        BookingLens.departingToday,
        BookingLens.departingTomorrow,
        BookingLens.next7,
        BookingLens.overdueTasks,
        BookingLens.unconfirmed,
        BookingLens.unpaid,
        BookingLens.refundOwed,
        BookingLens.attention,
      ]) {
        expect(applyLens(healthy, lens, now), isEmpty, reason: lens.id);
      }
      // …and still appears where it should.
      expect(applyLens(healthy, BookingLens.all, now).length, 1);
      expect(applyLens(healthy, BookingLens.ready, now).length, 1);
    });
  });

  group('the lenses answer the question they are labelled with', () {
    test('departing today means today, not "soon"', () {
      final all = [
        b(number: 'today', departsInDays: 0),
        b(number: 'tomorrow', departsInDays: 1),
        b(number: 'week', departsInDays: 6),
      ];
      expect(applyLens(all, BookingLens.departingToday, now).single.number,
          'today');
      expect(
          applyLens(all, BookingLens.departingTomorrow, now).single.number,
          'tomorrow');
      expect(applyLens(all, BookingLens.next7, now).length, 3);
    });

    test('a booking that already departed is not "next 7 days"', () {
      final all = [b(number: 'gone', departsInDays: -3)];
      expect(applyLens(all, BookingLens.next7, now), isEmpty);
    });

    test('awaiting supplier means no reference, whatever the tick says',
        () {
      final all = [
        b(number: 'ok'),
        b(number: 'waiting', status: ComponentStatus.requested),
      ];
      expect(applyLens(all, BookingLens.unconfirmed, now).single.number,
          'waiting');
    });

    test('check-ins today looks at HOTELS, not departures', () {
      final all = [
        b(number: 'flight', kind: 'flight', departsInDays: 0),
        b(number: 'hotel', kind: 'hotel', departsInDays: 0),
      ];
      expect(applyLens(all, BookingLens.checkInsToday, now).single.number,
          'hotel');
    });

    test('refund owed survives the booking being cancelled', () {
      // The whole reason cancellation is an object: a cancelled booking
      // drops off every other list, and the money owed must not drop
      // off with it.
      final all = [
        b(
          number: 'refund',
          stage: BookingStage.cancelled,
          cancellation: BookingCancellation(at: now, refundDuePkr: 50000),
        ),
      ];
      expect(applyLens(all, BookingLens.attention, now), isEmpty,
          reason: 'a cancelled booking must not keep raising alerts');
      expect(applyLens(all, BookingLens.refundOwed, now).length, 1,
          reason: 'but the money it owes must stay visible');
    });
  });

  group('a dormant booking is off every actionable board', () {
    for (final stage in [
      BookingStage.cancelled,
      BookingStage.completed,
      BookingStage.onHold,
    ]) {
      test('${stage.id} departing today is not chased', () {
        // A cancelled booking that keeps appearing on the departures
        // board teaches the desk the whole board is stale.
        final all = [
          b(
            number: 'x',
            stage: stage,
            departsInDays: 0,
            status: ComponentStatus.requested,
            tasks: [
              BookingTask(
                  code: 't',
                  title: 'Issue ticket',
                  blocking: true,
                  dueAt: now.subtract(const Duration(days: 2))),
            ],
          ),
        ];
        for (final lens in [
          BookingLens.departingToday,
          BookingLens.next7,
          BookingLens.unconfirmed,
          BookingLens.overdueTasks,
          BookingLens.attention,
        ]) {
          expect(applyLens(all, lens, now), isEmpty, reason: lens.id);
        }
      });
    }
  });

  group('needs attention is the union, and it is not everything', () {
    test('an overdue task puts a booking on it', () {
      final all = [
        b(number: 'x', departsInDays: 40, tasks: [
          BookingTask(
              code: 't',
              title: 'Get the visa',
              dueAt: now.subtract(const Duration(days: 1))),
        ]),
      ];
      expect(applyLens(all, BookingLens.attention, now).length, 1);
    });

    test('a quiet booking far out stays off it', () {
      expect(
          applyLens([b(number: 'x', departsInDays: 120)],
              BookingLens.attention, now),
          isEmpty);
    });
  });

  group('department scoping', () {
    const owner = StaffMember(
        email: 'o@x.dev', name: 'O', department: Department.superAdmin);
    const ticketing = StaffMember(
        email: 't@x.dev', name: 'T', department: Department.ticketing);
    const accounts = StaffMember(
        email: 'a@x.dev', name: 'A', department: Department.accounts);
    final all = [
      b(number: 'tick', dept: 'ticketing'),
      b(number: 'umrah', dept: 'umrah'),
    ];

    test('the owner sees everything', () {
      expect(visibleBookings(all, owner).length, 2);
    });

    test('a department sees its own', () {
      expect(visibleBookings(all, ticketing).single.number, 'tick');
    });

    test('a salesperson sees their own bookings, not a colleague\'s', () {
      const sana = StaffMember(
          email: 's@x.dev', name: 'S', department: Department.sales);
      final sales = [
        b(number: 'colleague', dept: 'sales'),
        b(number: 'given', dept: 'sales', assignedTo: 's@x.dev'),
      ];
      expect(visibleBookings(sales, sana).single.number, 'given');
      expect(visibleBookings(sales, accounts).length, 2);
      expect(visibleBookings(sales, owner).length, 2);
    });

    test('a booking waits to be posted until it has its invoice', () {
      final list = [
        b(number: 'posted'),
        b(number: 'waiting', invoice: ''),
        b(number: 'cancelled', invoice: '', stage: BookingStage.cancelled),
      ];
      expect(bookingsWaitingToPost(list).single.number, 'waiting');
    });

    test('accounts see every department, because they work the money',
        () {
      expect(visibleBookings(all, accounts).length, 2);
    });

    test('and a booking assigned to you personally follows you', () {
      final mixed = [b(number: 'mine', dept: 'umrah', assignedTo: 't@x.dev')];
      expect(visibleBookings(mixed, ticketing).single.number, 'mine');
    });

    test('signed out sees nothing', () {
      expect(visibleBookings(all, null), isEmpty);
    });
  });

  group('the wiring is real, not a placeholder', () {
    final src =
        File('lib/features/admin/admin_booking_crm.dart').readAsStringSync();

    test('the tile count and the list are the same function', () {
      // Two implementations of "needs attention" is how a board comes to
      // say 3 and show 5.
      expect(RegExp(r'applyLens\(').allMatches(src).length,
          greaterThanOrEqualTo(2));
      // The count of a lens and the rows under it: the same function
      // over the same invoices. (The unpaid lens reads the invoices
      // since the A-to-Z programme, which is why the count no longer
      // fits on one line; the pattern reads across the break.) A count
      // taken without the invoices would say 3 over a list of 5 on
      // exactly that lens.
      expect(
          RegExp(r'int n\(BookingLens l\) =>\s*'
                  r'applyLens\(all, l, now, invoices: invoices\)\.length;')
              .hasMatch(src),
          isTrue);
      expect(
          src.contains(
              'var rows = applyLens(mine, _lens, now, invoices: invoices);'),
          isTrue);
      expect(src.contains('_lensBar(mine, now, invoices)'), isTrue,
          reason: 'the counts are taken over the list the rows come from');
    });

    test('the section is registered and gated on an existing permission',
        () {
      final dash = File('lib/features/admin/admin_dashboard.dart')
          .readAsStringSync();
      expect(dash.contains('AdminBookingCrmSection'), isTrue);
      expect(dash.contains("_perm('bookings.view')"), isTrue);
    });

    test('the leads screen offers the conversion', () {
      final leads =
          File('lib/features/admin/admin_leads.dart').readAsStringSync();
      expect(leads.contains('Convert to booking'), isTrue);
      expect(leads.contains('bookingForLead'), isTrue,
          reason: 'it must refuse to convert the same lead twice');
      expect(leads.contains('BookingPrefill.fromLead('), isTrue,
          reason: 'the conversion opens the full form, prefilled — the '
              'one-question dialog it replaced left an empty booking '
              'and a message telling the operator to go and finish it');
    });

    test('write actions are hidden from a viewer', () {
      expect(src.contains("staffCan(me, 'bookings.update')"), isTrue);
      expect(src.contains('if (canManage)'), isTrue);
    });

    test('the rules make this collection staff-only', () {
      // `bookings` allows create: if true. This one must not — a
      // customer who could mint a confirmed booking would be putting
      // work on a department's board.
      final rules = File('firestore.rules').readAsStringSync();
      final at = rules.indexOf('match /confirmedBookings/{number}');
      expect(at, greaterThan(-1));
      final block = rules.substring(at, at + 1400);
      // Create and update are separate clauses now — cancelling takes
      // its own permission — but both still start from
      // `bookings.update`, and neither is public.
      expect(block.contains("allow create: if hasPerm('bookings.update')"),
          isTrue);
      expect(block.contains("allow update: if hasPerm('bookings.update')"),
          isTrue);
      expect(block.contains('allow create: if true'), isFalse);
    });
  });
  _detailPageGuards();
  _noPlaceholders();
}

// ── The detail page ──────────────────────────────────────────────────
//
// Source guards rather than widget tests: this page needs Firestore for
// its timeline stream and its repository, and the assertions that
// matter here are about what it REFUSES to do, which a widget test
// would not reach anyway.
void _detailPageGuards() {
  final src =
      File('lib/features/admin/booking_detail.dart').readAsStringSync();

  group('the detail page keeps the module honest', () {
    test('it posts nothing to the ledger', () {
      for (final forbidden in ['autoPost(', 'FinTxn(', "collection('finTxns')",
        'partyIdFor(']) {
        expect(src.contains(forbidden), isFalse, reason: forbidden);
      }
    });

    test('the money panel says where its figures come from', () {
      expect(src.contains('read from the invoice and the ledger'), isTrue);
      expect(src.contains('raiseBookingInvoice'), isTrue,
          reason: 'raising an invoice must go through the existing '
              'editor, which is the only path to the ledger');
    });

    test('a waiver cannot be recorded without a reason', () {
      // A waiver with no reason is a tick pretending to be a decision.
      expect(src.contains('if (reason.trim().isEmpty) return;'), isTrue);
    });

    test('a deadline is a moment, never a note', () {
      expect(src.contains('showDatePicker'), isTrue);
      expect(src.contains('tzLabel'), isTrue,
          reason: 'the clock it was quoted in is load-bearing — Makkah '
              'is two hours behind Lahore');
    });

    test('every write is gated on bookings.update', () {
      expect(src.contains("staffCan(me, 'bookings.update')"), isTrue);
      expect(src.contains('canManage'), isTrue);
    });

    test('but CANCELLING takes its own permission', () {
      // It ends a customer's arrangement and decides what they are
      // owed back. `bookings.cancel` sat in the catalogue and in two
      // department defaults and was checked NOWHERE — not in the
      // console and not in the rules.
      expect(src.contains("staffCan(me, 'bookings.cancel')"), isTrue);
      final rules = File('firestore.rules').readAsStringSync();
      final block = rules.substring(
          rules.indexOf('match /confirmedBookings/'));
      expect(block.contains("hasPerm('bookings.cancel')"), isTrue,
          reason: 'the console hiding a button is not enforcement');
    });

    test('the list can widen its own window', () {
      // The stream is capped at 300 for the read bill. Without a
      // button the 301st booking is unreachable — and the reports
      // panel tells the operator that "Load more" widens it.
      final list = File('lib/features/admin/admin_booking_crm.dart')
          .readAsStringSync();
      expect(list.contains('bookingWindowProvider.notifier'), isTrue);
      expect(list.contains('.widen()'), isTrue);
      final reports =
          File('lib/features/admin/booking_reports_panel.dart')
              .readAsStringSync();
      expect(reports.contains('"Load more"'), isTrue,
          reason: 'the promise and the button must both exist');
    });

    test('a booking that is GONE says so, rather than spinning', () {
      // Loading, denied and gone are three answers. A deleted booking
      // resolves to a null value with no error — which rendered a
      // spinner that could never stop, reachable by tapping a
      // notification about a booking somebody has since removed.
      expect(src.contains('async.hasValue && !async.hasError'), isTrue);
      expect(src.contains('is not there any more'), isTrue);
    });

    test('the component form is rendered from the SPEC', () {
      // This is the one place `fields` is touched. If it stopped being
      // spec-driven, a new service would need a new screen.
      expect(src.contains('bookingSpecFor(_kind).fields'), isTrue);
      expect(src.contains('for (final f in spec.fields) _field(f)'), isTrue);
    });

    test('the list opens the real page, not a placeholder', () {
      final list = File('lib/features/admin/admin_booking_crm.dart')
          .readAsStringSync();
      expect(list.contains('showBookingDetail(context, b.number)'), isTrue);
      expect(list.contains('Placeholder'), isFalse);
    });
  });
}

// ── No placeholder buttons ───────────────────────────────────────────
//
// The brief is explicit: "Do not leave placeholder buttons. Do not
// leave non-functional fields." A button that shows a snackbar
// explaining that the feature is coming is the exact thing it forbids,
// and it is what this screen briefly had.
void _noPlaceholders() {
  group('every control does what it says', () {
    final list = File('lib/features/admin/admin_booking_crm.dart')
        .readAsStringSync();
    final detail =
        File('lib/features/admin/booking_detail.dart').readAsStringSync();
    final reports =
        File('lib/features/admin/booking_reports_panel.dart')
            .readAsStringSync();
    final quick =
        File('lib/features/admin/booking_quick_add.dart').readAsStringSync();

    test('Add booking opens a real form', () {
      expect(list.contains('showNewBooking(context, ref)'), isTrue);
      expect(quick.contains('repo.create(draft)'), isTrue);
    });

    test('Add booking is ONE step, not five', () {
      // The old dialog created a booking with an EMPTY service on it and
      // sent the operator off to fill it in. The form now carries the
      // service's own fields and the price, and writes once.
      expect(quick.contains('_inputs.values()'), isTrue,
          reason: 'the service fields must reach the component');
      expect(quick.contains('sellPkr: sell'), isTrue,
          reason: 'the price must reach the component');
      expect('repo.create('.allMatches(quick).length, 1,
          reason: 'one write, at the end');
      // And nothing is left behind by a form somebody abandons.
      expect(quick.contains('BookingComponent(id: \'c1\')'), isFalse);
    });

    test('the desk is never asked what a booking cost', () {
      for (final leak in ['costPkr:', 'Cost (PKR)', 'marginPkr']) {
        expect(quick.contains(leak), isFalse, reason: leak);
      }
    });

    test('nothing on either screen promises a later slice', () {
      for (final weasel in ['coming in the next slice', 'is coming',
        'not yet implemented', 'TODO', 'Placeholder']) {
        expect(list.contains(weasel), isFalse, reason: '$weasel in list');
        expect(detail.contains(weasel), isFalse,
            reason: '$weasel in detail');
        expect(reports.contains(weasel), isFalse,
            reason: '$weasel in reports');
      }
    });

    test('Reports opens the reports drawer, and it exports for real', () {
      expect(list.contains('showBookingReports(context)'), isTrue);
      expect(reports.contains('exportSheet('), isTrue);
      expect(reports.contains('exportPdf('), isTrue);
    });

    test('the form refuses a booking with no name and no price', () {
      // The phone number is optional by owner directive — a walk-in who
      // will not give one is still a sale. A name and a price are not
      // optional: one is how the customer is recognised next time, the
      // other is what nobody would ever chase.
      expect(quick.contains('needs a customer name'), isTrue);
      expect(quick.contains('what the customer is paying'), isTrue);
      expect(quick.contains("labelText: 'WhatsApp number'"), isTrue,
          reason: 'the phone field carries no asterisk');
    });

    test('a required service field stops the save and says which', () {
      expect(quick.contains('_inputs.missing()'), isTrue);
      expect(quick.contains('still needs:'), isTrue);
    });

    test('a failed create keeps what was typed', () {
      // The dialog stays open and names the error, rather than closing
      // and losing a whole form.
      expect(quick.contains('nothing was written'), isTrue);
    });

    test('a lead can hand the form everything it already knows', () {
      // Retyping a name and a number the system has had all along is how
      // one customer becomes two with one digit different.
      expect(quick.contains('class BookingPrefill'), isTrue);
      for (final carried in ['customerName', 'phone', 'leadId',
        'requestRef', 'quotationNumber']) {
        expect(quick.contains(carried), isTrue, reason: carried);
      }
    });
  });
}

/// The two axes the stage enum deliberately does not carry.
void _filters() {
  ConfirmedBooking travelling(int inDays) => ConfirmedBooking(
        number: 'MF-BKG-1',
        components: [
          BookingComponent(
            id: 'c1',
            kind: 'flight',
            startAt: DateTime.utc(2026, 8, 23).add(Duration(days: inDays)),
          ),
        ],
      ).rollUp(now: DateTime.utc(2026, 8, 23));

  final now = DateTime.utc(2026, 8, 23);

  group('payment is its own axis, not a booking stage', () {
    BookingMoney money({
      bool invoice = true,
      int total = 1000,
      int paid = 0,
    }) =>
        BookingMoney(
          sellPkr: 1000,
          costPkr: 0,
          invoicedPkr: invoice ? total : 0,
          receivedPkr: invoice ? paid : 0,
          hasInvoice: invoice,
          invoiceStatus: invoice ? 'sent' : '',
        );

    test('no invoice is not the same as unpaid', () {
      // The desk chases these two differently: one needs an invoice
      // raising, the other needs a customer telephoning.
      expect(PaymentFilter.noInvoice.matches(money(invoice: false)), isTrue);
      expect(PaymentFilter.unpaid.matches(money(invoice: false)), isFalse);
      expect(PaymentFilter.unpaid.matches(money()), isTrue);
    });

    test('part paid is strictly between nothing and all of it', () {
      expect(PaymentFilter.part.matches(money(paid: 400)), isTrue);
      expect(PaymentFilter.part.matches(money(paid: 0)), isFalse);
      expect(PaymentFilter.part.matches(money(paid: 1000)), isFalse);
    });

    test('overpaid still counts as paid', () {
      // A customer who paid too much is not one to chase for money.
      expect(PaymentFilter.paid.matches(money(paid: 1200)), isTrue);
    });

    test('All really means all of them', () {
      for (final m in [money(), money(invoice: false), money(paid: 1000)]) {
        expect(PaymentFilter.any.matches(m), isTrue);
      }
    });
  });

  group('the travel window filters on when they FLY', () {
    test('the windows nest, soonest inside furthest', () {
      final soon = travelling(3);
      expect(TravelWindow.week.matches(soon, now), isTrue);
      expect(TravelWindow.month.matches(soon, now), isTrue);
      expect(TravelWindow.quarter.matches(soon, now), isTrue);
      expect(TravelWindow.past.matches(soon, now), isFalse);
    });

    test('a departure next month is not in the next 7 days', () {
      final later = travelling(45);
      expect(TravelWindow.week.matches(later, now), isFalse);
      expect(TravelWindow.month.matches(later, now), isFalse);
      expect(TravelWindow.quarter.matches(later, now), isTrue);
    });

    test('already travelled is its own answer', () {
      final gone = travelling(-10);
      expect(TravelWindow.past.matches(gone, now), isTrue);
      expect(TravelWindow.week.matches(gone, now), isFalse);
    });

    test('a booking with no travel date is findable, not lost', () {
      // Undated bookings are the ones most likely to be wrong, so there
      // has to be a way to list exactly them.
      const undated = ConfirmedBooking(number: 'MF-BKG-2');
      expect(TravelWindow.undated.matches(undated, now), isTrue);
      expect(TravelWindow.week.matches(undated, now), isFalse);
      expect(TravelWindow.past.matches(undated, now), isFalse);
      expect(TravelWindow.any.matches(undated, now), isTrue);
    });
  });
}
