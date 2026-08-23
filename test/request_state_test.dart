/// The two states the procurement board is FOR.
///
/// These used to be an `if` chain inside a `ListTile`'s trailing edge,
/// where they could not be tested and could not be sorted. Pulling them
/// out is only worth it if the meaning survives exactly — so this pins
/// each branch, and above all the ORDER of the branches, which is where
/// a "move" quietly becomes a behaviour change.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/features/admin/request_state.dart';

HotelRequest _req({
  bool done = false,
  int delivered = 0,
  bool failed = false,
  String held = '',
  bool noVendor = false,
  List<String> missing = const [],
  Map<String, dynamic> email = const {},
  Map<String, dynamic> wa = const {},
}) =>
    HotelRequest(
      id: 'r1',
      number: 'MF-REQ-20260823-0001',
      customerName: 'Ayesha Khan',
      phone: '+923001234567',
      city: 'Lahore',
      checkIn: DateTime.utc(2026, 9, 3),
      checkOut: DateTime.utc(2026, 9, 8),
      fanoutDone: done,
      fanoutDelivered: delivered,
      fanoutFailed: failed,
      fanoutHeld: held,
      fanoutNoVendor: noVendor,
      fanoutMissing: missing,
      emailStatus: email,
      waStatus: wa,
    );

void main() {
  group('did it reach a supplier', () {
    test('no vendor matched is its own state, not "waiting"', () {
      final st = requestPipelineState(_req(done: true, noVendor: true));
      expect(st.label, 'NO VENDOR MATCHED');
      expect(st.tone, RequestTone.bad);
      expect(st.detail, contains('not one configured vendor matched'));
    });

    test('held names what is missing, so the fix is on screen', () {
      final st = requestPipelineState(_req(
          held: 'missing required fields', missing: ['check-in', 'rooms']));
      expect(st.label, 'HELD');
      expect(st.detail, contains('check-in, rooms'));
    });

    test('pipeline off is quiet, not an error — somebody chose it', () {
      final st = requestPipelineState(_req(held: 'pipeline off'));
      expect(st.label, 'PIPELINE OFF');
      expect(st.tone, RequestTone.quiet);
    });

    test('"it ran and nothing accepted the row" is LOUD', () {
      // This is the one that used to read as silence: the board showed
      // "0 quotes" when the truth was "nothing was ever delivered".
      final st =
          requestPipelineState(_req(done: true, failed: true, delivered: 0));
      expect(st.label, 'DELIVERY FAILED');
      expect(st.tone, RequestTone.bad);
    });

    test('a partial failure that still delivered is NOT a failure', () {
      // failed:true with delivered>0 means some sheets took it. Calling
      // that "DELIVERY FAILED" would send a desk chasing a non-problem.
      final st =
          requestPipelineState(_req(done: true, failed: true, delivered: 2));
      expect(st.label, 'DELIVERED 2');
      expect(st.tone, RequestTone.good);
    });

    test('not sent and delivered-to-nobody are different answers', () {
      expect(requestPipelineState(_req()).label, 'NOT SENT');
      expect(requestPipelineState(_req(done: true)).label, 'DELIVERED 0');
    });

    test('the branch ORDER is preserved — held beats delivery-failed', () {
      // Both conditions true at once. The original `if` chain tested
      // held first, and a request that never ran because it was held
      // must not be reported as a delivery failure.
      final st = requestPipelineState(
          _req(held: 'awaiting approval', failed: true, delivered: 0));
      expect(st.label, 'HELD');
    });

    test('and no-vendor beats everything', () {
      final st = requestPipelineState(
          _req(noVendor: true, held: 'x', failed: true, delivered: 0));
      expect(st.label, 'NO VENDOR MATCHED');
    });
  });

  group('did it reach the customer', () {
    test('nothing attempted is a dash, not a failure', () {
      final st = requestDeliveryState(_req());
      expect(st.label, '—');
      expect(st.tone, RequestTone.quiet);
    });

    test('both channels good', () {
      final st = requestDeliveryState(_req(
          email: {'ok': true, 'via': 'smtp'}, wa: {'ok': true}));
      expect(st.label, 'EMAILED + WHATSAPP');
      expect(st.tone, RequestTone.good);
    });

    test('one channel failing names WHICH, and carries the error', () {
      final st = requestDeliveryState(_req(
          email: {'ok': false, 'error': 'mailbox full'},
          wa: {'ok': true}));
      expect(st.label, 'EMAIL FAILED');
      expect(st.tone, RequestTone.bad);
      expect(st.detail, contains('mailbox full'));
    });

    test('both failing says both', () {
      final st = requestDeliveryState(_req(
          email: {'ok': false, 'error': 'a'}, wa: {'ok': false, 'error': 'b'}));
      expect(st.label, 'EMAIL + WHATSAPP FAILED');
    });

    test('email only, and it worked', () {
      final st = requestDeliveryState(_req(email: {'ok': true, 'via': 'smtp'}));
      expect(st.label, 'EMAILED');
    });
  });

  group('sorting puts what needs a human first', () {
    test('rank orders broken before waiting before done', () {
      final ranks = [
        requestPipelineState(_req(done: true, noVendor: true)).rank,
        requestPipelineState(_req(held: 'x')).rank,
        requestPipelineState(_req()).rank,
        requestPipelineState(_req(held: 'pipeline off')).rank,
        requestPipelineState(_req(done: true, delivered: 3)).rank,
      ];
      // Strictly non-decreasing in that order: bad, warn, not-sent,
      // off, delivered.
      for (var i = 1; i < ranks.length; i++) {
        expect(ranks[i], greaterThanOrEqualTo(ranks[i - 1]),
            reason: 'rank $i went backwards: $ranks');
      }
    });

    test('sorting alphabetically would be wrong, which is why rank '
        'exists', () {
      // "DELIVERED 3" < "HELD" as text, so an alphabetical sort buries
      // the held request under the finished ones.
      expect('DELIVERED 3'.compareTo('HELD'), lessThan(0));
      expect(requestPipelineState(_req(done: true, delivered: 3)).rank,
          greaterThan(requestPipelineState(_req(held: 'x')).rank));
    });
  });

  group('needs attention is one predicate, not four conditions', () {
    test('a bad pipeline state counts', () {
      expect(requestNeedsAttention(_req(done: true, noVendor: true)), isTrue);
    });

    test('a bad customer delivery counts too', () {
      expect(
          requestNeedsAttention(
              _req(done: true, delivered: 2, email: {'ok': false})),
          isTrue);
    });

    test('and a clean request does not', () {
      expect(
          requestNeedsAttention(_req(
              done: true, delivered: 2, email: {'ok': true, 'via': 'smtp'})),
          isFalse);
    });
  });
}
