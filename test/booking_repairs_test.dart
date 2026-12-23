// Repairs of 22 December on the booking file (audit 29): a cancelled
// service is quiet, its papers stay, a deadline keeps the clock it was
// typed on, and the service form does not wipe what it has no box for.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/features/admin/booking_documents.dart';
import 'package:mavensfly/features/admin/booking_service_form.dart';

final _now = DateTime.utc(2026, 12, 22, 9);

ConfirmedBooking _booking({
  BookingStage stage = BookingStage.confirmed,
  ComponentStatus flight = ComponentStatus.cancelled,
  DateTime? travels,
}) =>
    ConfirmedBooking(
      number: 'MF-BKG-1',
      stage: stage,
      customerName: 'Test Traveller One',
      createdAt: _now,
      travelStartAt: travels,
      components: [
        BookingComponent(
          id: 'f1',
          kind: 'flight',
          status: flight,
          sellPkr: 185000,
          deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: _now.subtract(const Duration(hours: 1))),
          ],
        ),
        const BookingComponent(
          id: 'h1',
          kind: 'hotel',
          status: ComponentStatus.confirmed,
          supplierRef: 'HCN-1',
          sellPkr: 240000,
        ),
      ],
      tasks: [
        BookingTask(
            code: 'f1:issue',
            title: 'Ticket issued',
            componentId: 'f1',
            blocking: true,
            dueAt: _now.subtract(const Duration(hours: 2))),
      ],
    );

void main() {
  group('a cancelled service (BOOKINGS-E12, E13)', () {
    test('raises no alarm and holds nothing up', () {
      final b = _booking();
      expect(b.overdueTasks(_now), isEmpty);
      expect(b.blockers, isEmpty);
      expect(b.allDeadlines(), isEmpty);
      expect(b.tierAt(_now), AlertTier.none);
      expect(b.isTravelReady, isTrue);
      // The task itself is still there for the list to show.
      expect(b.tasks, hasLength(1));
      expect(b.stillAsked(b.tasks.single), isFalse);
    });

    test('the same service alive raises all of it', () {
      final b = _booking(flight: ComponentStatus.requested);
      expect(b.overdueTasks(_now), hasLength(1));
      expect(b.blockers, hasLength(1));
      expect(b.allDeadlines(), hasLength(1));
      expect(b.tierAt(_now), isNot(AlertTier.none));
      expect(b.isTravelReady, isFalse);
    });

    test('is not in what the booking sells for', () {
      expect(_booking().sellPkr, 240000);
      expect(_booking(flight: ComponentStatus.requested).sellPkr, 425000);
    });

    test('a cancelled booking is quiet and never "ready for travel"', () {
      final b = _booking(
          stage: BookingStage.cancelled, flight: ComponentStatus.requested);
      expect(b.overdueTasks(_now), isEmpty);
      expect(b.allDeadlines(), isEmpty);
      expect(b.isTravelReady, isFalse);
    });

    test('a booking on hold is quiet, and ready only when the work is done',
        () {
      final open = _booking(
          stage: BookingStage.onHold, flight: ComponentStatus.requested);
      expect(open.overdueTasks(_now), isEmpty);
      expect(open.isTravelReady, isFalse);
      expect(_booking(stage: BookingStage.onHold).isTravelReady, isTrue);
    });
  });

  test('no travel date is written as none, so the old one does not stand '
      '(BOOKINGS-E33)', () {
    // The save merges: a date that was left out stayed in the record.
    final m = _booking().toMap();
    for (final key in ['travelStartAt', 'travelEndAt', 'nextDeadlineAt']) {
      expect(m.containsKey(key), isTrue, reason: key);
      expect(m[key], isNull, reason: key);
    }
    expect(_booking(travels: _now).toMap()['travelStartAt'],
        _now.toIso8601String());
  });

  group('a deadline on the clock it was typed on (BOOKINGS-E21)', () {
    test('23:59 in Saudi Arabia is 01:59 the next day in Lahore', () {
      final d = BookingDeadline.quotedAt(DateTime(2027, 1, 5, 23, 59),
          kind: DeadlineKind.freeCancel, tzLabel: 'KSA');
      expect(d.at, DateTime.utc(2027, 1, 5, 20, 59));
      expect(d.shown, DateTime(2027, 1, 5, 23, 59));
      final back = BookingDeadline.fromMap(d.toMap())!;
      expect(back.at, d.at);
      expect(back.shown, d.shown);
      expect(back.tzLabel, 'KSA');
    });

    test('Pakistan time is five hours ahead of world time', () {
      final d = BookingDeadline.quotedAt(DateTime(2027, 1, 5, 18),
          kind: DeadlineKind.ticketing, tzLabel: 'PKT');
      expect(d.at, DateTime.utc(2027, 1, 5, 13));
      expect(d.shown, DateTime(2027, 1, 5, 18));
    });

    test('one kept before that shows what it always showed', () {
      final old = BookingDeadline.fromMap({
        'kind': 'freeCancel',
        'at': '2027-01-05T18:59:00.000Z',
        'tzLabel': 'KSA',
      })!;
      expect(old.quoted, isFalse);
      expect(old.shown, old.at.toLocal());
      expect(old.toMap().containsKey('quoted'), isFalse);
    });
  });

  test('saving the service form keeps what it has no box for (BOOKINGS-E23)',
      () {
    final kept = fieldsWithoutBox('transport', const {
      'fromInvoice': 'MF-INV-20261222-0007#1',
      'invoiceLine': 'Transport · Jeddah to Makkah',
      'travellers': 'Test Traveller One\nTest Traveller Two',
      'vehicle': 'HiAce',
      'serviceDate': '2027-01-05',
      'pickupTime': '14:30',
      'sellCurrency': 'SAR',
      'sellBasis_vehicles': 2,
    });
    expect(kept.keys,
        containsAll(['fromInvoice', 'invoiceLine']));
    // Those the form writes itself: one it leaves out was cleared there.
    expect(kept.containsKey('vehicle'), isFalse);
    expect(kept.containsKey('serviceDate'), isFalse);
    expect(kept.containsKey('pickupTime'), isFalse);
    expect(kept.containsKey('sellCurrency'), isFalse);
    expect(kept.containsKey('sellBasis_vehicles'), isFalse);
  });

  group('the files of a cancelled service (BOOKINGS-E8)', () {
    BookingDocument file(String id, String slot, String service) =>
        BookingDocument(
            id: id,
            slot: slot,
            label: slot,
            fileName: '$id.jpg',
            mime: 'image/jpeg',
            componentId: service,
            uploadedAt: _now);

    test('stay on the booking and say whose they are', () {
      final b = _booking();
      final files = [
        file('ticket', 'ticket', 'f1'),
        file('voucher', 'voucher', 'h1'),
        file('note', '', ''),
        file('visa', 'visa', 'gone'),
      ];
      expect([for (final d in looseDocuments(files, b)) d.id],
          ['ticket', 'note', 'visa']);
      expect(documentServiceNote(b, files[0]),
          '${bookingSpecFor('flight').label}, cancelled');
      expect(documentServiceNote(b, files[1]), '');
      expect(documentServiceNote(b, files[2]), '');
      expect(documentServiceNote(b, files[3]), 'service taken off');
      // The service alive again: the file is back in its own place.
      expect(
          [
            for (final d in looseDocuments(
                files, _booking(flight: ComponentStatus.requested)))
              d.id
          ],
          ['note', 'visa']);
    });
  });
}
