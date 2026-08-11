import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking.dart';
import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/data/models/inquiry.dart';
import 'package:mavensfly/data/models/procurement.dart';

/// The procurement spine: one reference format, one lifecycle, one
/// category list, shared by every service.
///
/// Most of what is asserted here is a bug that reached a customer once.
void main() {
  group('request references', () {
    test('every issued reference matches the published shape', () {
      final r = math.Random(7);
      for (var i = 0; i < 500; i++) {
        final ref = newRequestRef(random: r);
        expect(requestRefPattern.hasMatch(ref), isTrue, reason: ref);
      }
    });

    test('carries the date it was issued, so age is readable off it', () {
      final ref = newRequestRef(now: DateTime.utc(2026, 8, 10, 9, 30));
      expect(ref, startsWith('MF-REQ-260810-'));
    });

    test('is issued without touching the network', () {
      // The whole reason this is client-side: a visitor whose submission
      // fails still leaves with something to quote back to us. If this
      // ever needs a Future, that promise is broken.
      expect(newRequestRef(), isA<String>());
    });

    test('a new Inquiry issues one; a stored one keeps what it had', () {
      expect(
        Inquiry(name: 'A', phone: '03001234567', message: 'x').requestRef,
        matches(requestRefPattern),
      );
      expect(
        Inquiry.fromMap('id', {'requestRef': 'MF-REQ-260101-1234'}).requestRef,
        'MF-REQ-260101-1234',
      );
      // Filed before references existed. It must stay empty rather than
      // acquire a fresh, invented reference on every rebuild of the list.
      expect(Inquiry.fromMap('id', const {}).requestRef, '');
    });

    test('a new Booking issues one; a stored one keeps what it had', () {
      expect(
        Booking(packageId: 'p', packageTitle: 'T', customerName: 'A',
                phone: '0300').requestRef,
        matches(requestRefPattern),
      );
      expect(Booking.fromMap('id', const {}).requestRef, '');
    });

    test('the reference reaches Firestore', () {
      final m = Inquiry(name: 'A', phone: '0300', message: 'x').toMap();
      expect(m['requestRef'], matches(requestRefPattern));
    });
  });

  group('the tracker can find what it issued', () {
    // The rule the tracker uses to tell "a reference" from "a phone
    // number". It used to be startsWith('HR'|'TR'|'FR'), which stopped
    // matching the moment references became MF-REQ- — so a customer
    // typing the reference they had just been given fell through to the
    // phone branch, which read "2608104821" out of MF-REQ-260810-4821,
    // matched nothing, and told them no such request existed.
    bool looksLikeReference(String input) =>
        RegExp(r'[A-Z]').hasMatch(input.toUpperCase());

    test('a reference this system issues is recognised as one', () {
      for (var i = 0; i < 50; i++) {
        expect(looksLikeReference(newRequestRef()), isTrue);
      }
    });

    test('the old per-service references still are', () {
      for (final old in ['HR-260718-4821', 'TR-260718-4821',
                         'FR-260718-4821']) {
        expect(looksLikeReference(old), isTrue, reason: old);
      }
    });

    test('a phone number is not mistaken for a reference', () {
      for (final phone in ['03211234567', '0321-123 4567',
                           '+92 321 1234567', '3211234567']) {
        expect(looksLikeReference(phone), isFalse, reason: phone);
      }
    });

    test('lower case works — people do not type in capitals', () {
      expect(looksLikeReference('mf-req-260810-4821'), isTrue);
    });
  });

  group('RequestStatus', () {
    test('cancelled is not progress', () {
      expect(RequestStatus.cancelled.step, -1);
      expect(RequestStatus.cancelled.isAbandoned, isTrue);
      expect(RequestStatus.cancelled.isTerminal, isTrue);
      expect(RequestStatus.track, isNot(contains(RequestStatus.cancelled)));
    });

    test('no step below cancelled — the tracker bug cannot recur', () {
      // The customer-facing tracker ticks every step whose `step` is below
      // the current one. Cancelled sat at the END of the old enum, so a
      // cancelled Makkah request rendered every step green through
      // "Voucher Issued" with a live Book Now button under it.
      for (final s in RequestStatus.track) {
        expect(s.step > RequestStatus.cancelled.step, isTrue,
            reason: '${s.id} would render as complete on a cancelled '
                'request');
      }
    });

    test('the track is contiguous and ordered', () {
      final steps = [for (final s in RequestStatus.track) s.step];
      expect(steps, List.generate(steps.length, (i) => i));
    });

    test('every legacy status name still resolves', () {
      // These are the names sitting in Firestore right now. A miss here
      // means byId falls back to newRequest and a confirmed booking shows
      // the customer "New".
      const stored = {
        'received': RequestStatus.newRequest,
        'sentToVendors': RequestStatus.sentToVendors,
        'waitingVendors': RequestStatus.waitingForResponse,
        'quotesReceived': RequestStatus.quotationsReceived,
        'underReview': RequestStatus.underReview,
        'hotelSelected': RequestStatus.rateSelected,
        'availabilityConfirmed': RequestStatus.rateSelected,
        'awaitingCustomer': RequestStatus.awaitingCustomer,
        'paymentPending': RequestStatus.paymentPending,
        'paymentReceived': RequestStatus.confirmed,
        'confirmed': RequestStatus.confirmed,
        'voucherIssued': RequestStatus.confirmed,
        'completed': RequestStatus.completed,
        'cancelled': RequestStatus.cancelled,
      };
      stored.forEach((name, expected) {
        expect(RequestStatus.byId(name), expected, reason: name);
      });
    });

    test('a legacy cancelled request stays cancelled', () {
      // The one that must never regress: it decides whether a customer is
      // shown a Book Now button.
      final r = HotelRequest.fromMap('x', {
        'number': 'HR-260718-4821',
        'status': 'cancelled',
        'city': 'Makkah',
        'checkIn': '2026-09-01T00:00:00Z',
        'checkOut': '2026-09-08T00:00:00Z',
        'customerName': 'A',
        'phone': '0300',
      });
      expect(r.status.isAbandoned, isTrue);
    });

    test('new statuses round-trip through Firestore', () {
      for (final s in RequestStatus.values) {
        expect(RequestStatus.byId(s.id), s);
        expect(RequestStatus.byId(s.name), s);
      }
    });

    test('unknown input is New, never a crash', () {
      expect(RequestStatus.byId(null), RequestStatus.newRequest);
      expect(RequestStatus.byId('nonsense'), RequestStatus.newRequest);
    });
  });

  group('ServiceCategory', () {
    test('a group ticket is not an air ticket', () {
      // Both strings contain "ticket". Order of matching decides which
      // vendors hear about the request.
      expect(ServiceCategory.fromLabel('Group Ticket'),
          ServiceCategory.groupTicket);
      expect(ServiceCategory.fromLabel('Air Ticket'), ServiceCategory.flight);
    });

    test('ground handling is not a tour', () {
      expect(ServiceCategory.fromLabel('Ground Handling'),
          ServiceCategory.groundHandling);
    });

    test('the forms\' own wording resolves', () {
      const cases = {
        'hotel': ServiceCategory.hotel,
        'Hotel Booking': ServiceCategory.hotel,
        'Makkah accommodation': ServiceCategory.hotel,
        'transport': ServiceCategory.transport,
        'Ziyarat transfer': ServiceCategory.transport,
        'flight': ServiceCategory.flight,
        'Umrah 15-day': ServiceCategory.umrah,
        'Hajj 2027': ServiceCategory.hajj,
        'Turkey visa': ServiceCategory.visa,
        'Baku holiday package': ServiceCategory.tour,
      };
      cases.forEach((raw, expected) {
        expect(ServiceCategory.fromLabel(raw), expected, reason: raw);
      });
    });

    test('unknown and empty fall to other, not to a wrong desk', () {
      expect(ServiceCategory.fromLabel(''), ServiceCategory.other);
      expect(ServiceCategory.fromLabel(null), ServiceCategory.other);
      expect(ServiceCategory.fromLabel('qqq'), ServiceCategory.other);
    });

    test('a request resolves its own category', () {
      final r = HotelRequest.fromMap('x', {
        'service': 'flight',
        'checkIn': '2026-09-01T00:00:00Z',
        'checkOut': '2026-09-01T00:00:00Z',
        'customerName': 'A',
        'phone': '0300',
        'city': 'LHE → JED',
        'number': 'MF-REQ-260810-1000',
      });
      expect(r.category, ServiceCategory.flight);
    });
  });
}
