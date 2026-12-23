// Reports, and the four ways a report lies.
//
//   1. It shows a booking that belongs to another desk. Handled by the
//      caller (`myBookingsProvider`), so what is asserted here is that
//      the builder never widens the list it was given.
//   2. Its selector says one thing and its title another — the "visa
//      status" report that quietly drops the applications with nothing
//      filed yet, which are the only ones anybody needs.
//   3. Its columns are hand-written per service, so the eleventh
//      service gets a worse report than the first, or none.
//   4. The CSV does not match the screen.
//
// The last one is asserted structurally: there is exactly one builder,
// and the panel calls it once.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart'
    show InvoiceDoc, InvoiceItem;
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/features/admin/booking_reports.dart';

final now = DateTime.utc(2026, 8, 22, 9);

BookingComponent comp({
  String id = 'c1',
  String kind = 'flight',
  ComponentStatus status = ComponentStatus.confirmed,
  String ref = 'REF1',
  int? startsInDays,
  int? endsInDays,
  Map<String, dynamic> fields = const {},
  List<BookingDeadline> deadlines = const [],
  int cost = 0,
  int sell = 0,
}) =>
    BookingComponent(
      id: id,
      kind: kind,
      status: status,
      supplierRef: ref,
      supplierName: 'Supplier A',
      startAt:
          startsInDays == null ? null : now.add(Duration(days: startsInDays)),
      endAt: endsInDays == null ? null : now.add(Duration(days: endsInDays)),
      fields: fields,
      deadlines: deadlines,
      costPkr: cost,
      sellPkr: sell,
      pax: 2,
    );

ConfirmedBooking bk({
  required String number,
  BookingStage stage = BookingStage.confirmed,
  List<BookingComponent> components = const [],
  List<BookingTask> tasks = const [],
  String invoice = 'MF-INV-1',
  BookingCancellation cancellation = const BookingCancellation(),
  DateTime? createdAt,
}) =>
    ConfirmedBooking(
      number: number,
      stage: stage,
      dept: 'ticketing',
      customerName: 'Ayesha Khan',
      phone: '03001234567',
      invoiceNumber: invoice,
      components: components.isEmpty ? [comp()] : components,
      tasks: tasks,
      cancellation: cancellation,
      createdAt: createdAt ?? now,
    ).rollUp(now: now);

List<List<String>> run(String id, List<ConfirmedBooking> all,
        {Map<String, int> totals = const {},
        Map<String, int> paid = const {},
        ReportPeriod period = ReportPeriod.any}) =>
    buildBookingReport(bookingReportById(id)!, all, now,
            invoiceTotals: totals, invoicePaid: paid, period: period)
        .rows;

void main() {
  group('the catalogue is coherent', () {
    test('every report has a unique id', () {
      final ids = kBookingReports.map((r) => r.id).toList();
      expect(ids.length, ids.toSet().length);
    });

    test('every report says what it excludes', () {
      for (final r in kBookingReports) {
        expect(r.title.trim(), isNotEmpty, reason: r.id);
        expect(r.blurb.trim().length, greaterThan(20),
            reason: '${r.id} has no usable description');
      }
    });

    test('EVERY service in the spec table gets a report', () {
      // The §22 promise, kept where it is easiest to break: adding a
      // service must give it a report with no code in this file.
      for (final key in kBookingSpecs.keys) {
        if (key == 'hajj') continue; // an alias of umrah, same spec
        expect(bookingReportById('svc_$key'), isNotNull,
            reason: '$key has no report');
      }
    });

    test('and a service report carries THAT service\'s columns', () {
      final flight = buildBookingReport(
          bookingReportById('svc_flight')!, const [], now);
      final hotel = buildBookingReport(
          bookingReportById('svc_hotel')!, const [], now);
      expect(flight.headers, contains('Airline'));
      expect(flight.headers, contains('PNR / airline locator'));
      expect(flight.headers.contains('Check-in'), isFalse);
      expect(hotel.headers, contains('Check-in'));
      expect(hotel.headers, contains('Nights/days'));
      expect(hotel.headers.contains('Airline'), isFalse,
          reason: 'the same defect as a hotel campaign asking for a '
              'cabin class, in a report');
    });

    test('a service with no end date gets no end columns', () {
      final visa = buildBookingReport(
          bookingReportById('svc_visa')!, const [], now);
      expect(visa.headers.contains('Nights/days'), isFalse);
      expect(bookingSpecFor('visa').wantsEnd, isFalse);
    });

    test('a stay counted by age has its travellers, not a nought', () {
      // Hotel check-ins count a stay by age: 59 adults and a child, and no
      // bare number beside them.
      BookingComponent stay(int pax, Map<String, dynamic> fields) =>
          BookingComponent(id: 'inv1', kind: 'hotel', pax: pax, fields: fields);
      final t = buildBookingReport(
          bookingReportById('svc_hotel')!,
          [
            bk(number: 'B1', components: [
              stay(0, {'adults': '59', 'children': '1', 'infants': ''}),
              stay(60, {}),
              // The number somebody typed beside the ages stands.
              stay(7, {'adults': '4'}),
              stay(0, {}),
            ]),
          ],
          now);
      final at = t.headers.indexOf('Travellers');
      expect([for (final r in t.rows) r[at]], ['60', '60', '7', '0']);
    });

    test('an empty book produces an empty table on every report', () {
      for (final r in kBookingReports) {
        final t = buildBookingReport(r, const [], now);
        expect(t.rows, isEmpty, reason: r.id);
        expect(t.headers, isNotEmpty, reason: '${r.id} has no columns');
      }
    });

    test('every row has exactly as many cells as there are headers', () {
      // A ragged row is a CSV that opens with columns shifted one to
      // the left from some line down, which is worse than no export.
      final all = [
        bk(number: 'B1', components: [
          comp(kind: 'flight', fields: {'airline': 'PK'}),
          comp(id: 'c2', kind: 'hotel', startsInDays: 3, endsInDays: 7),
        ]),
        bk(number: 'B2', stage: BookingStage.cancelled, cancellation:
            BookingCancellation(at: now, refundDuePkr: 5000)),
        bk(number: 'B3', components: [comp(kind: 'visa')]),
      ];
      for (final r in kBookingReports) {
        final t = buildBookingReport(r, all, now);
        for (final row in t.rows) {
          expect(row.length, t.headers.length,
              reason: '${r.id} produced a ragged row');
        }
      }
    });
  });

  group('a report selects what its title claims', () {
    test('visa status includes applications with NOTHING filed yet', () {
      // The one that matters. A visa report that only lists submitted
      // applications hides exactly the cases that are about to be late.
      final all = [
        bk(number: 'filed', components: [
          comp(kind: 'visa', ref: 'V-1', startsInDays: -3),
        ]),
        bk(number: 'nothing', components: [
          comp(kind: 'visa', ref: '', status: ComponentStatus.requested),
        ]),
        bk(number: 'flight-only'),
      ];
      final rows = run('visa', all);
      expect(rows.map((r) => r.first), containsAll(['filed', 'nothing']));
      expect(rows.length, 2);
    });

    test('upcoming travel excludes cancelled and completed', () {
      final all = [
        bk(number: 'live', components: [comp(startsInDays: 5)]),
        bk(number: 'gone',
            stage: BookingStage.cancelled,
            components: [comp(startsInDays: 5)]),
        bk(number: 'done',
            stage: BookingStage.completed,
            components: [comp(startsInDays: 5)]),
        bk(number: 'far', components: [comp(startsInDays: 90)]),
      ];
      expect(run('upcoming', all).map((r) => r.first), ['live']);
    });

    test('check-ins are HOTEL components, not any component', () {
      final all = [
        bk(number: 'hotel', components: [
          comp(kind: 'hotel', startsInDays: 2, endsInDays: 6),
        ]),
        bk(number: 'flight', components: [comp(startsInDays: 2)]),
      ];
      expect(run('checkins', all).map((r) => r.first), ['hotel']);
      expect(run('departures', all).map((r) => r.first), ['flight']);
    });

    test('check-outs are the other end of the same stay', () {
      final all = [
        bk(number: 'leaving', components: [
          // Checked in before the window opened; leaves inside it.
          comp(kind: 'hotel', startsInDays: -4, endsInDays: 3),
        ]),
      ];
      expect(run('checkins', all), isEmpty);
      expect(run('checkouts', all).map((r) => r.first), ['leaving']);
    });

    test('awaiting supplier catches "confirmed" with nothing to prove it',
        () {
      final all = [
        bk(number: 'proven', components: [comp(ref: 'PNR123')]),
        bk(number: 'unproven', components: [comp(ref: '')]),
      ];
      // `unproven` is marked confirmed and carries no reference — the
      // state that reads as done on every screen and is not.
      expect(run('unconfirmed', all).map((r) => r.first), ['unproven']);
    });

    test('no invoice raised is revenue the books have not seen', () {
      final all = [
        bk(number: 'billed'),
        bk(number: 'unbilled', invoice: ''),
        bk(number: 'cancelled-unbilled',
            invoice: '',
            stage: BookingStage.cancelled),
      ];
      expect(run('nopaper', all).map((r) => r.first), ['unbilled']);
    });

    test('refunds owed is the one list a cancelled booking stays on', () {
      final all = [
        bk(number: 'owed',
            stage: BookingStage.cancelled,
            cancellation:
                BookingCancellation(at: now, refundDuePkr: 40000)),
        bk(number: 'settled',
            stage: BookingStage.cancelled,
            cancellation: BookingCancellation(
                at: now, refundDuePkr: 40000, refundPaidAt: now)),
        bk(number: 'no-refund',
            stage: BookingStage.cancelled,
            cancellation: BookingCancellation(at: now)),
      ];
      expect(run('refunds', all).map((r) => r.first), ['owed']);
      expect(run('cancelled', all).length, 3);
    });

    test('ticketing time limits list only bookings that HAVE one', () {
      final all = [
        bk(number: 'ttl', components: [
          comp(deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: now.add(const Duration(hours: 20))),
          ]),
        ]),
        bk(number: 'none'),
      ];
      expect(run('ttl', all).map((r) => r.first), ['ttl']);
    });

    test('free-cancellation deadlines are their own list', () {
      final all = [
        bk(number: 'free', components: [
          comp(kind: 'hotel', deadlines: [
            BookingDeadline(
                kind: DeadlineKind.freeCancel,
                at: now.add(const Duration(days: 4))),
          ]),
        ]),
        bk(number: 'none'),
      ];
      expect(run('freecancel', all).map((r) => r.first), ['free']);
      expect(run('ttl', all), isEmpty);
    });

    test('all bookings really means all of them', () {
      final all = [
        bk(number: 'a'),
        bk(number: 'b', stage: BookingStage.cancelled),
        bk(number: 'c', stage: BookingStage.completed),
      ];
      expect(run('all', all).length, 3);
    });

    test('no report ever returns a booking it was not given', () {
      for (final r in kBookingReports) {
        if (r.aggregate) continue; // its first cell is a GROUP, not a number
        final t = buildBookingReport(r, [bk(number: 'ONLY')], now);
        for (final row in t.rows) {
          expect(row.first, 'ONLY', reason: r.id);
        }
      }
    });

    test('an aggregate report totals the bookings it was given, and only '
        'those', () {
      final one = bk(
          number: 'ONLY',
          components: [comp(sell: 1000, cost: 400)],
          invoice: '');
      for (final r in kBookingReports.where((r) => r.aggregate)) {
        final t = buildBookingReport(r, [one], now);
        // One group, then TOTAL. Not a row per booking.
        expect(t.rows.length, 2, reason: r.id);
        expect(t.rows.last.first, 'TOTAL', reason: r.id);
        expect(t.rows.last[1], '1', reason: r.id);
        expect(t.rows.last[2], '1000', reason: r.id);
        expect(t.rows.last[3], '400', reason: r.id);
        expect(t.rows.last[4], '600', reason: r.id);
        expect(t.rows.last[5], '60%', reason: r.id);
      }
    });

    test('an aggregate report with nothing in it has no TOTAL row either',
        () {
      for (final r in kBookingReports.where((r) => r.aggregate)) {
        expect(buildBookingReport(r, const [], now).rows, isEmpty,
            reason: r.id);
      }
    });
  });

  group('a service report is one row per COMPONENT', () {
    test('two hotels on one booking are two rows', () {
      final all = [
        bk(number: 'B1', components: [
          comp(id: 'h1', kind: 'hotel', startsInDays: 1, endsInDays: 4,
              fields: {'hotelName': 'Swissotel', 'city': 'Makkah'}),
          comp(id: 'h2', kind: 'hotel', startsInDays: 4, endsInDays: 7,
              fields: {'hotelName': 'Anwar Al Madinah', 'city': 'Madinah'}),
          comp(id: 'f1', kind: 'flight'),
        ]),
      ];
      final rows = run('svc_hotel', all);
      expect(rows.length, 2);
      expect(rows.map((r) => r.join(' ')).join(' '),
          contains('Swissotel'));
      expect(rows.map((r) => r.join(' ')).join(' '),
          contains('Anwar Al Madinah'));
      expect(rows.map((r) => r.join(' ')).join(' ').contains('Air ticket'),
          isFalse);
    });

    test('the nights column is the span, not a guess', () {
      final all = [
        bk(number: 'B1', components: [
          comp(kind: 'hotel', startsInDays: 1, endsInDays: 8),
        ]),
      ];
      final t = buildBookingReport(
          bookingReportById('svc_hotel')!, all, now);
      final i = t.headers.indexOf('Nights/days');
      expect(t.rows.single[i], '7');
    });

    test('a spec field with no value is an empty cell, never "null"', () {
      final all = [
        bk(number: 'B1', components: [comp(kind: 'flight', fields: {})]),
      ];
      final t = buildBookingReport(
          bookingReportById('svc_flight')!, all, now);
      expect(t.rows.single.contains('null'), isFalse);
      expect(t.rows.single[t.headers.indexOf('Airline')], '');
    });
  });

  group('the margin report agrees with the ledger, not with itself', () {
    test('an invoice total overrides the component estimate', () {
      final all = [
        bk(number: 'B1', invoice: 'MF-INV-9', components: [
          comp(cost: 100000, sell: 120000),
        ]),
      ];
      final t = buildBookingReport(
          bookingReportById('margin')!, all, now,
          invoiceTotals: {'MF-INV-9': 150000},
          invoicePaid: {'MF-INV-9': 50000});
      final r = t.rows.single;
      String cell(String h) => r[t.headers.indexOf(h)];
      expect(cell('Selling'), '150000',
          reason: 'the invoice is the document the customer was sent');
      expect(cell('Cost'), '100000');
      expect(cell('Margin'), '50000');
      expect(cell('Received'), '50000');
      expect(cell('Outstanding'), '100000');
    });

    test('with no invoice it falls back to the components and says so '
        'by showing zero invoiced', () {
      final all = [
        bk(number: 'B1', invoice: '', components: [
          comp(cost: 80000, sell: 100000),
        ]),
      ];
      final t = buildBookingReport(
          bookingReportById('margin')!, all, now);
      final r = t.rows.single;
      String cell(String h) => r[t.headers.indexOf(h)];
      expect(cell('Selling'), '100000');
      expect(cell('Invoiced'), '0');
      expect(cell('Margin %'), '20%');
    });

    test('a zero selling price prints no percentage rather than a '
        'division by zero', () {
      final all = [bk(number: 'B1', invoice: '', components: [comp()])];
      final t = buildBookingReport(
          bookingReportById('margin')!, all, now);
      expect(t.rows.single[t.headers.indexOf('Margin %')], '');
    });

    test('cancelled bookings are out of the margin report', () {
      final all = [
        bk(number: 'live', components: [comp(sell: 1000)]),
        bk(number: 'dead',
            stage: BookingStage.cancelled,
            components: [comp(sell: 1000)]),
      ];
      expect(run('margin', all).map((r) => r.first), ['live']);
    });
  });

  group('daily, weekly and monthly are about when it was SOLD', () {
    final aug = DateTime.utc(2026, 8, 22, 9); // a Saturday
    ConfirmedBooking on(String number, DateTime at) =>
        bk(number: number, createdAt: at);

    test('today is the local day, and yesterday is not in it', () {
      final all = [
        on('today', aug),
        on('yesterday', aug.subtract(const Duration(days: 1))),
      ];
      expect(run('all', all, period: ReportPeriod.today).map((r) => r.first),
          ['today']);
    });

    test('the week starts on Monday', () {
      // 22 Aug 2026 is a Saturday; Monday the 17th is in the week,
      // Sunday the 16th is not.
      final all = [
        on('mon', DateTime.utc(2026, 8, 17, 12)),
        on('sun', DateTime.utc(2026, 8, 16, 12)),
      ];
      final got = run('all', all, period: ReportPeriod.week)
          .map((r) => r.first)
          .toList();
      expect(got, contains('mon'));
      expect(got.contains('sun'), isFalse);
    });

    test('this month and last month do not overlap', () {
      final all = [
        on('aug', DateTime.utc(2026, 8, 2, 12)),
        on('jul', DateTime.utc(2026, 7, 30, 12)),
        on('jun', DateTime.utc(2026, 6, 30, 12)),
      ];
      expect(run('all', all, period: ReportPeriod.month).map((r) => r.first),
          ['aug']);
      expect(
          run('all', all, period: ReportPeriod.lastMonth)
              .map((r) => r.first),
          ['jul']);
    });

    test('a booking with no creation date is in "any time" and in '
        'nothing else', () {
      final orphan = ConfirmedBooking(
          number: 'ORPHAN', dept: 'ticketing', components: [comp()]);
      for (final p in ReportPeriod.values) {
        final got = run('all', [orphan], period: p);
        expect(got.isEmpty, p != ReportPeriod.any, reason: p.id);
      }
    });

    test('the period narrows a report without changing its selector', () {
      final all = [
        bk(number: 'old',
            components: [comp(startsInDays: 3)],
            createdAt: DateTime.utc(2026, 5, 1)),
        bk(number: 'new', components: [comp(startsInDays: 3)]),
      ];
      expect(run('upcoming', all).length, 2);
      expect(
          run('upcoming', all, period: ReportPeriod.today)
              .map((r) => r.first),
          ['new']);
    });
  });

  group('the export is the thing on the screen', () {
    final panel =
        File('lib/features/admin/booking_reports_panel.dart')
            .readAsStringSync();

    test('the panel builds the table ONCE and exports that', () {
      expect('buildBookingReport('.allMatches(panel).length, 1,
          reason: 'a second build is how a CSV comes to disagree with '
              'the preview it was downloaded from');
      expect(panel.contains('table.headers'), isTrue);
      expect(panel.contains('table.rows'), isTrue);
    });

    test('it exports through the shared branded writers', () {
      expect(panel.contains("import '../../core/utils/export/exporter.dart'"),
          isTrue);
      expect(panel.contains('exportSheet('), isTrue);
      expect(panel.contains('exportPdf('), isTrue);
    });

    test('it is department-scoped like the list, not the raw stream', () {
      expect(panel.contains('myBookingsProvider'), isTrue);
      expect(panel.contains('confirmedBookingsProvider'), isFalse,
          reason: 'a CSV is the easiest place to leak another desk’s '
              'bookings, because nobody reads one expecting a filter');
    });

    test('an empty sheet is not exported: the button says why', () {
      expect(panel.contains('Nothing to export: no rows match.'), isTrue);
    });

    test('the preview is capped and says so', () {
      expect(panel.contains('kReportPreviewRows'), isTrue);
      expect(panel.contains('The export contains all of them.'), isTrue);
    });
  });

  group('the download says what it is', () {
    test('the filename carries the report, the scope and the date', () {
      final r = bookingReportById('upcoming')!;
      expect(reportFileName(r, ReportPeriod.any, DateTime(2026, 8, 22)),
          'mavensfly-bookings-upcoming-20260822.csv');
      expect(reportFileName(r, ReportPeriod.month, DateTime(2026, 8, 22)),
          'mavensfly-bookings-upcoming-month-20260822.csv');
    });

    test('the PDF note states the filter and the count', () {
      final note = reportNote(bookingReportById('upcoming')!,
          ReportPeriod.today, 4, DateTime(2026, 8, 22));
      expect(note, contains('4 rows'));
      expect(note, contains('booked today'));
      expect(note, contains('22/08/2026'));
    });

    test('one row is not "1 rows"', () {
      expect(
          reportNote(kBookingReports.first, ReportPeriod.any, 1,
              DateTime(2026, 8, 22)),
          contains('1 row ·'));
    });
  });

  group('Selling is revenue, net of tax', () {
    // The ledger posts a sale net of tax (wave 12); the report used to
    // count the tax-inclusive grand total, so Profit by Service, Day and
    // Month disagreed with the P&L for the same month by every rupee of
    // tax on every invoiced booking.
    InvoiceDoc inv(String number, {int tax = 0, String status = 'paid'}) =>
        InvoiceDoc(
          id: number,
          number: number,
          customerName: 'Ayesha Khan',
          phone: '03001234567',
          dept: 'umrah',
          items: [InvoiceItem(title: 'Umrah package', unitPkr: 300000)],
          taxPkr: tax,
          paidPkr: 0,
          status: status,
        );

    test('a taxed invoice contributes its revenue, not its total', () {
      final taxed = inv('MF-INV-1', tax: 15000);
      expect(taxed.totalPkr - taxed.revenuePkr, 15000);
      expect(invoiceSellingTotals([taxed])['MF-INV-1'], taxed.revenuePkr);
    });

    test('an untaxed invoice is unchanged', () {
      final plain = inv('MF-INV-2');
      expect(invoiceSellingTotals([plain])['MF-INV-2'], plain.totalPkr);
    });

    test('a cancelled invoice contributes nothing', () {
      expect(invoiceSellingTotals([inv('MF-INV-3', status: 'cancelled')]),
          isEmpty);
      expect(invoicePaidTotals([inv('MF-INV-3', status: 'cancelled')]),
          isEmpty);
    });
  });
}
