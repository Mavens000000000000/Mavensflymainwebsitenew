/// How a price is charged, and the one place a total is worked out.
///
/// A rate is "per room per night", "per person", "per vehicle per day"…
/// The total is the rate times each quantity its basis names. Every
/// form that takes a price uses [priceTotal]; none multiplies by hand.
library;

/// One way of charging: its factors are the quantities the rate is
/// multiplied by, in order.
class PricingBasis {
  const PricingBasis(this.id, this.label, this.factors);
  final String id;
  final String label;
  final List<String> factors;
}

const kTotalBasis = PricingBasis('total', 'Total amount', []);

const _all = <PricingBasis>[
  kTotalBasis,
  PricingBasis('roomNight', 'Per room per night', ['rooms', 'nights']),
  PricingBasis('personNight', 'Per person per night', ['persons', 'nights']),
  PricingBasis('room', 'Per room', ['rooms']),
  PricingBasis('night', 'Per night', ['nights']),
  PricingBasis('person', 'Per person', ['persons']),
  PricingBasis('vehicle', 'Per vehicle', ['vehicles']),
  PricingBasis('vehicleDay', 'Per vehicle per day', ['vehicles', 'days']),
  PricingBasis('day', 'Per day', ['days']),
  PricingBasis('sector', 'Per person per sector', ['persons', 'sectors']),
  PricingBasis('group', 'Per group', ['groups']),
  PricingBasis('unit', 'Per unit', ['units']),
];

PricingBasis pricingBasis(String id) =>
    _all.firstWhere((b) => b.id == id, orElse: () => kTotalBasis);

/// The ways a service of [kind] is charged in the trade, commonest
/// first after "Total amount".
List<PricingBasis> pricingBasesFor(String kind) {
  final ids = switch (kind) {
    'hotel' => ['roomNight', 'personNight', 'room', 'person', 'night'],
    'transport' => ['vehicle', 'vehicleDay', 'day', 'person'],
    'flight' || 'groupTicket' => ['person', 'sector'],
    'visa' || 'umrah' || 'hajj' => ['person', 'group'],
    'tour' => ['person', 'group', 'day'],
    _ => ['unit', 'person'],
  };
  return [kTotalBasis, for (final i in ids) pricingBasis(i)];
}

/// "2 rooms", "1 night".
String factorWords(String factor, int n) {
  final one = switch (factor) {
    'persons' => 'person',
    _ => factor.substring(0, factor.length - 1),
  };
  return '$n ${n == 1 ? one : factor}';
}

/// Money as whole hundredths, so no total carries a binary fraction.
int _cents(num v) => (v * 100).round();

/// [rate] times every quantity. A missing or zero quantity is refused
/// (null): a total is never worked out on a guessed 1.
num? priceTotal(num rate, PricingBasis basis, Map<String, int> qty) {
  var cents = _cents(rate);
  for (final f in basis.factors) {
    final n = qty[f] ?? 0;
    if (n <= 0) return null;
    cents *= n;
  }
  return cents / 100;
}

/// The multiplier alone: 2 rooms x 6 nights = 12.
int? priceQuantity(PricingBasis basis, Map<String, int> qty) {
  var n = 1;
  for (final f in basis.factors) {
    final q = qty[f] ?? 0;
    if (q <= 0) return null;
    n *= q;
  }
  return n;
}

/// "2 rooms × 6 nights".
String factorsWords(PricingBasis basis, Map<String, int> qty) =>
    [for (final f in basis.factors) factorWords(f, qty[f] ?? 0)].join(' × ');

String _plain(num v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// "100 × 2 rooms × 6 nights = SAR 1200".
String priceBreakdown(
    num rate, PricingBasis basis, Map<String, int> qty, String currency) {
  final total = priceTotal(rate, basis, qty);
  if (basis.factors.isEmpty || total == null) return '';
  return '${_plain(rate)} × ${factorsWords(basis, qty)} = '
      '$currency ${_plain(total)}';
}

/// Hotel nights: check-out day minus check-in day, never less than 0.
int nightsOf(DateTime? checkIn, DateTime? checkOut) {
  if (checkIn == null || checkOut == null) return 0;
  final a = DateTime.utc(checkIn.year, checkIn.month, checkIn.day);
  final b = DateTime.utc(checkOut.year, checkOut.month, checkOut.day);
  final n = b.difference(a).inDays;
  return n < 0 ? 0 : n;
}

/// The quantities a form already knows, for seeding the boxes.
Map<String, int> pricingCounts(
    {DateTime? start,
    DateTime? end,
    Map<String, dynamic> fields = const {},
    int pax = 0}) {
  int f(String k) => int.tryParse('${fields[k] ?? ''}'.trim()) ?? 0;
  final nights = nightsOf(start?.toLocal(), end?.toLocal());
  final people = f('adults') + f('children');
  return {
    'rooms': f('rooms'),
    'nights': nights,
    'persons': people > 0 ? people : (pax > 0 ? pax : f('pax')),
    // Service days count both ends: Monday to Wednesday is three days.
    'days': start == null ? 0 : (end == null ? 1 : nights + 1),
    'vehicles': f('vehicles'),
  };
}
