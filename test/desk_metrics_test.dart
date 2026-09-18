import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/fx.dart';
import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/data/models/procurement.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

/// A dashboard that is quietly wrong is worse than one that is missing,
/// because it is trusted. These assert the cases where an obvious
/// implementation gives a confident wrong number.
void main() {
  final t0 = DateTime(2026, 8, 10, 9);

  HotelRequest req(String ref, RequestStatus status, {DateTime? at}) =>
      HotelRequest(
        number: ref,
        customerName: 'A',
        phone: '0300',
        city: 'Makkah',
        checkIn: t0,
        checkOut: t0,
        status: status,
        createdAt: at ?? t0,
      );

  VendorQuote quote(String ref, String vendor,
          {bool available = true, int rate = 185000, DateTime? at}) =>
      VendorQuote(
        id: '${vendor}_$ref',
        requestNumber: ref,
        vendorId: vendor,
        vendorName: vendor,
        available: available,
        rate: rate,
        respondedAt: at,
      );

  group('the board', () {
    test('every status is present, including the empty ones', () {
      // A tile that disappears when it empties makes the row jump about
      // as work moves through it, and "0 cancelled" is information.
      final m = deskMetrics(requests: [], quotes: [], rates: FxRates.empty);
      expect(m.byStatus.length, RequestStatus.values.length);
      expect(m.byStatus[RequestStatus.cancelled], 0);
    });

    test('requests are counted under their own status', () {
      final m = deskMetrics(requests: [
        req('a', RequestStatus.newRequest),
        req('b', RequestStatus.sentToVendors),
        req('c', RequestStatus.sentToVendors),
      ], quotes: [], rates: FxRates.empty);
      expect(m.byStatus[RequestStatus.sentToVendors], 2);
      expect(m.total, 3);
    });
  });

  group('awaiting vendors means we asked and nobody answered', () {
    test('a distributed request with no quotes counts', () {
      final m = deskMetrics(
          requests: [req('a', RequestStatus.sentToVendors)], quotes: [], rates: FxRates.empty);
      expect(m.awaitingVendors, 1);
    });

    test('one that has a quote does not', () {
      final m = deskMetrics(
        requests: [req('a', RequestStatus.sentToVendors)],
        quotes: [quote('a', 'v1')],
       rates: FxRates.empty);
      expect(m.awaitingVendors, 0);
    });

    test('a brand-new request nobody has distributed does NOT count', () {
      // Nobody was asked. Counting it as "awaiting vendors" sends the
      // desk chasing suppliers who never received anything, which is the
      // same mistake the reminder scheduler refuses to make.
      final m = deskMetrics(
          requests: [req('a', RequestStatus.newRequest)], quotes: [], rates: FxRates.empty);
      expect(m.awaitingVendors, 0);
    });

    test('a cancelled request is never awaiting anything', () {
      final m = deskMetrics(
          requests: [req('a', RequestStatus.cancelled)], quotes: [], rates: FxRates.empty);
      expect(m.awaitingVendors, 0);
    });
  });

  group('response rate', () {
    test('is null with no quotes, not zero', () {
      // "0%" against no data reads as a catastrophe rather than silence,
      // and somebody will act on it.
      expect(deskMetrics(requests: [], quotes: [], rates: FxRates.empty).responseRate, isNull);
    });

    test('counts available against everything that came back', () {
      final m = deskMetrics(requests: [], quotes: [
        quote('a', 'v1'),
        quote('a', 'v2', available: false),
        quote('b', 'v1'),
        quote('b', 'v2'),
      ], rates: FxRates.empty);
      expect(m.responseRate, 0.75);
      expect(m.available, 3);
      expect(m.notAvailable, 1);
    });
  });

  group('how long suppliers take', () {
    test('is the MEDIAN, not the mean', () {
      // One supplier answering a stale request three weeks late drags an
      // average into uselessness. The number exists to answer "how long
      // do I normally wait".
      final m = deskMetrics(
        requests: [req('a', RequestStatus.quotationsReceived, at: t0)],
        quotes: [
          quote('a', 'v1', at: t0.add(const Duration(hours: 2))),
          quote('a', 'v2', at: t0.add(const Duration(hours: 3))),
          quote('a', 'v3', at: t0.add(const Duration(days: 21))),
        ],
        rates: FxRates.empty,
      );
      expect(m.medianResponse, const Duration(hours: 3));
    });

    test('a reply stamped before the request is ignored', () {
      // A clock disagreement, not a supplier who answered instantly. It
      // would otherwise pull the median towards zero.
      final m = deskMetrics(
        requests: [req('a', RequestStatus.quotationsReceived, at: t0)],
        quotes: [
          quote('a', 'v1', at: t0.subtract(const Duration(hours: 5))),
          quote('a', 'v2', at: t0.add(const Duration(hours: 4))),
        ],
        rates: FxRates.empty,
      );
      expect(m.medianResponse, const Duration(hours: 4));
    });

    test('is null when nothing can be measured', () {
      final m = deskMetrics(requests: [], quotes: [quote('a', 'v1')], rates: FxRates.empty);
      expect(m.medianResponse, isNull);
    });
  });

  group('the spread of quotes', () {
    test('ignores declines and blanks', () {
      // A supplier who said "not available" has not quoted PKR 0, and a
      // zero would become the lowest quotation on the dashboard.
      final m = deskMetrics(requests: [], quotes: [
        quote('a', 'v1', rate: 185000),
        quote('a', 'v2', rate: 0),
        quote('a', 'v3', available: false, rate: 100),
        quote('a', 'v4', rate: 240000),
      ], rates: FxRates.empty);
      expect(m.lowestQuotePkr, 185000);
      expect(m.highestQuotePkr, 240000);
    });

    test('is zero when nothing has been quoted', () {
      final m = deskMetrics(requests: [], quotes: [], rates: FxRates.empty);
      expect(m.lowestQuotePkr, 0);
      expect(m.hasQuotes, isFalse);
    });
  });

  group('a supplier\'s own record', () {
    test('is measured against what they were ASKED', () {
      // Counting against every request in the system would score a hotel
      // supplier down for not quoting air tickets.
      final r = vendorResponsiveness(
        askedRefs: {'a', 'b', 'c', 'd'},
        theirQuotes: [quote('a', 'v1'), quote('b', 'v1')],
        requestCreatedAt: {},
      );
      expect(r.asked, 4);
      expect(r.answered, 2);
      expect(r.rate, 0.5);
    });

    test('a quote for something they were not sent does not count', () {
      final r = vendorResponsiveness(
        askedRefs: {'a'},
        theirQuotes: [quote('a', 'v1'), quote('zzz', 'v1')],
        requestCreatedAt: {},
      );
      expect(r.answered, 1);
    });

    test('below three requests there is no rate', () {
      // Two out of two is not a 100% record, it is two requests — and
      // showing it as a rate invites a decision the data cannot support.
      expect(
          vendorResponsiveness(
                  askedRefs: {'a', 'b'},
                  theirQuotes: [quote('a', 'v1'), quote('b', 'v1')],
                  requestCreatedAt: {})
              .rate,
          isNull);
    });
  });

  group('who owes an answer right now', () {
    test('counts each supplier on each request they have not answered', () {
      final pending = pendingVendorResponses(
        askedByRef: {
          'a': {'v1', 'v2', 'v3'},
          'b': {'v1'},
        },
        quotes: [quote('a', 'v1'), quote('b', 'v1')],
      );
      expect(pending, 2);
    });

    test('a supplier answering one request still owes the other', () {
      final pending = pendingVendorResponses(
        askedByRef: {
          'a': {'v1'},
          'b': {'v1'},
        },
        quotes: [quote('a', 'v1')],
      );
      expect(pending, 1);
    });

    test('nothing asked means nothing pending', () {
      expect(pendingVendorResponses(askedByRef: {}, quotes: []), 0);
    });
  });

  test('durations read the way a person would say them', () {
    expect(humanDuration(null), '—');
    expect(humanDuration(const Duration(minutes: 40)), '40m');
    expect(humanDuration(const Duration(hours: 6)), '6h');
    expect(humanDuration(const Duration(days: 3)), '3d');
  });
}
