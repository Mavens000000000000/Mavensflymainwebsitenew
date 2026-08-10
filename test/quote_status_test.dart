import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/quote_status.dart';

/// A per-vendor status that lies is worse than none: an operator told
/// "Responded" stops chasing. So almost all of this is derived from
/// events the system actually recorded, and the tests are mostly about
/// the cases where a stored field would have drifted.
void main() {
  VendorStatus status({
    bool delivered = true,
    bool hasQuote = false,
    bool available = false,
    int rate = 0,
    ReviewDecision decision = ReviewDecision.pending,
  }) =>
      vendorStatusOf(
        delivered: delivered,
        hasQuote: hasQuote,
        available: available,
        rate: rate,
        decision: decision,
      );

  group('what actually happened', () {
    test('a supplier we never reached is NOT "no reply yet"', () {
      // They have no sheet endpoint and no WhatsApp number — we never
      // asked. Showing them as awaiting a reply blames a supplier for
      // our own configuration, and sends the desk chasing a phantom.
      expect(status(delivered: false), VendorStatus.notSent);
    });

    test('reached and silent is awaiting a response', () {
      expect(status(delivered: true), VendorStatus.awaitingResponse);
    });

    test('a decline is not silence', () {
      expect(status(hasQuote: true, available: false),
          VendorStatus.notAvailable);
    });

    test('replied without a number is its own state', () {
      // "Available, rate blank" is a supplier who ticked the box and
      // moved on. It is neither an offer nor a decline, and collapsing
      // it into either loses the one action that helps: ask them again.
      expect(status(hasQuote: true, available: true, rate: 0),
          VendorStatus.noRate);
    });

    test('a real quote is a rate received', () {
      expect(status(hasQuote: true, available: true, rate: 185000),
          VendorStatus.rateReceived);
    });
  });

  group('a decision outranks the numbers', () {
    test('approved stays approved', () {
      expect(
          status(
              hasQuote: true,
              available: true,
              rate: 185000,
              decision: ReviewDecision.approved),
          VendorStatus.approved);
    });

    test('rejected stays rejected even with a live rate', () {
      expect(
          status(
              hasQuote: true,
              available: true,
              rate: 185000,
              decision: ReviewDecision.rejected),
          VendorStatus.rejected);
    });

    test('a revision request survives the supplier being unavailable', () {
      // The desk asked for a new quote. Until one arrives, that is the
      // state — whatever the old row still says.
      expect(
          status(
              hasQuote: true,
              available: false,
              decision: ReviewDecision.revision),
          VendorStatus.revisionRequested);
    });
  });

  group('who is owed a reminder', () {
    final now = DateTime(2026, 8, 10, 12);

    test('a supplier who has not replied is owed one', () {
      final d = overdueBy(
        status: VendorStatus.awaitingResponse,
        sentAt: now.subtract(const Duration(hours: 5)),
        now: now,
      );
      expect(d, const Duration(hours: 5));
    });

    test('a supplier asked to revise is still owed one', () {
      expect(
          overdueBy(
              status: VendorStatus.revisionRequested,
              sentAt: now.subtract(const Duration(hours: 2)),
              now: now),
          isNotNull);
    });

    test('a supplier who answered is owed nothing', () {
      // Reminding somebody about a request they answered yesterday is
      // how a procurement contact starts muting you.
      for (final s in [
        VendorStatus.rateReceived,
        VendorStatus.notAvailable,
        VendorStatus.approved,
        VendorStatus.rejected,
        VendorStatus.noRate,
      ]) {
        expect(
            overdueBy(
                status: s,
                sentAt: now.subtract(const Duration(days: 3)),
                now: now),
            isNull,
            reason: s.name);
      }
    });

    test('a supplier we never reached is owed nothing either', () {
      // Chasing them would be chasing our own missing configuration.
      expect(
          overdueBy(
              status: VendorStatus.notSent,
              sentAt: now.subtract(const Duration(days: 3)),
              now: now),
          isNull);
    });

    test('no send time means no reminder, not an instant one', () {
      expect(
          overdueBy(
              status: VendorStatus.awaitingResponse, sentAt: null, now: now),
          isNull);
    });

    test('a clock skew into the future does not fire a reminder', () {
      // Server timestamps and browser clocks disagree. A negative wait
      // must not read as "overdue by a very large number".
      expect(
          overdueBy(
              status: VendorStatus.awaitingResponse,
              sentAt: now.add(const Duration(hours: 1)),
              now: now),
          isNull);
    });
  });

  test('review decisions survive a round trip through Firestore', () {
    for (final d in ReviewDecision.values) {
      expect(ReviewDecision.byId(d.id), d);
    }
    expect(ReviewDecision.byId(null), ReviewDecision.pending);
    expect(ReviewDecision.byId('nonsense'), ReviewDecision.pending);
  });
}
