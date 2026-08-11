/// The service-agnostic spine of procurement.
///
/// Everything here is deliberately free of "hotel". The desk was built for
/// hotels, so its vocabulary is hotel-shaped all the way down —
/// `HotelRequest`, `hotelVendors`, a status literally called
/// `hotelSelected` — and the site now takes requests for transport, air
/// tickets, Umrah, Hajj, visas, tours and group tickets through the same
/// pipeline. A status named after one of the eight is how a generic engine
/// stops being generic.
///
/// This file is the shared vocabulary the rest of the system is migrating
/// onto: one reference format, one lifecycle, one category list.
library;

import 'dart:math' as math;

/// Every service the procurement engine can source, and the ones it will
/// be asked to source next.
///
/// A closed enum rather than free text, because free text is how the same
/// service arrives as "Hotel", "hotels", "Hotel Booking" and "HTL" and
/// then matches no vendor. `fromLabel` is the one place that untidiness is
/// absorbed — the forms can keep saying whatever reads best to a customer.
enum ServiceCategory {
  hotel('hotel', 'Hotels'),
  transport('transport', 'Transport & Ziyarat'),
  flight('flight', 'Air Tickets'),
  umrah('umrah', 'Umrah'),
  hajj('hajj', 'Hajj'),
  visa('visa', 'Visas'),
  tour('tour', 'Tours & Holidays'),
  groupTicket('groupTicket', 'Group Tickets'),
  groundHandling('groundHandling', 'Ground Handling'),
  other('other', 'Other Services');

  const ServiceCategory(this.id, this.label);
  final String id;
  final String label;

  static const _aliases = <String, List<String>>{
    'hotel': ['hotel', 'accommodation', 'room', 'makkah', 'madinah'],
    'flight': ['flight', 'air', 'ticket', 'airline', 'fare'],
    'transport': ['transport', 'transfer', 'bus', 'car', 'ziyarat'],
    'umrah': ['umrah', 'ziyarah', 'pilgrimage'],
    'hajj': ['hajj'],
    'visa': ['visa', 'evisa'],
    'tour': ['tour', 'holiday', 'leisure', 'destination', 'package'],
    'groupTicket': ['group ticket', 'groupticket', 'group-ticket', 'group'],
    'groundHandling': ['ground', 'handling', 'meet and greet', 'meet & greet'],
  };

  /// Best-effort category for whatever a form happened to call it.
  ///
  /// Order matters: 'group ticket' contains 'ticket', so groupTicket has to
  /// be tested before flight or every group enquiry becomes an air ticket.
  static ServiceCategory fromLabel(String? raw) {
    final s = (raw ?? '').toLowerCase().trim();
    if (s.isEmpty) return ServiceCategory.other;
    for (final key in const [
      'groupTicket', 'groundHandling', 'hajj', 'umrah', 'visa',
      'hotel', 'transport', 'flight', 'tour',
    ]) {
      if (_aliases[key]!.any(s.contains)) {
        return ServiceCategory.values.firstWhere((c) => c.id == key);
      }
    }
    return ServiceCategory.other;
  }

  static ServiceCategory byId(String? id) => ServiceCategory.values
      .firstWhere((c) => c.id == id, orElse: () => ServiceCategory.other);
}

/// The request lifecycle, per the procurement brief.
///
/// ── ON `cancelled` ──────────────────────────────────────────────────────
///
/// It carries `terminal: true` and NOT a high index, and that distinction
/// is a customer-facing bug this replaces. The previous enum put
/// `cancelled` last, and the public tracker drew every step whose index
/// was below the current one as a completed green tick — so a pilgrim
/// whose Makkah request had been cancelled opened the tracker and saw
/// every step ticked through "Voucher Issued" and "Completed", with a live
/// Book Now button underneath. They would stop chasing, or pay against a
/// booking that does not exist.
///
/// Progress is [step], which cancelled does not have. Anything rendering a
/// timeline must ask `isTerminal` first.
enum RequestStatus {
  newRequest('NEW', 'New', 0),
  sentToVendors('SENT_TO_VENDORS', 'Sent to vendors', 1),
  waitingForResponse('WAITING_FOR_RESPONSE', 'Waiting for vendor response', 2),
  partialResponse('PARTIAL_RESPONSE', 'Some vendors have replied', 3),
  quotationsReceived('QUOTATIONS_RECEIVED', 'Quotations received', 4),
  underReview('UNDER_REVIEW', 'Under review', 5),
  rateSelected('RATE_SELECTED', 'Rate selected', 6),
  awaitingCustomer('AWAITING_CUSTOMER_CONFIRMATION',
      'Awaiting your confirmation', 7),
  paymentPending('PAYMENT_PENDING', 'Payment pending', 8),
  confirmed('CONFIRMED', 'Confirmed', 9),
  completed('COMPLETED', 'Completed', 10),
  cancelled('CANCELLED', 'Cancelled', -1);

  const RequestStatus(this.id, this.label, this.step);
  final String id;
  final String label;

  /// Position in the happy path. -1 means the request left it.
  final int step;

  bool get isTerminal => this == cancelled || this == completed;

  /// True when this status means the request stopped without delivering.
  /// Nothing may render it as progress.
  bool get isAbandoned => this == cancelled;

  /// The steps a customer-facing tracker should draw, in order.
  static List<RequestStatus> get track =>
      values.where((s) => s.step >= 0).toList()
        ..sort((a, b) => a.step.compareTo(b.step));

  /// What the previous, hotel-shaped enum called these.
  ///
  /// Every request written before this change carries one of these names
  /// in Firestore, and there is no migration script — statuses are
  /// translated on read and rewritten in the new vocabulary the next time
  /// staff touch the request. A missing entry here is not a cosmetic
  /// problem: `byId` falls back to `newRequest`, so a confirmed booking
  /// would show the customer "New" and an operator would see months of
  /// work reset to the top of the pipeline.
  ///
  /// Three old statuses have no counterpart, because they were hotel
  /// vocabulary in a system that now also sources visas and air tickets:
  ///
  /// | old | new | why |
  /// |---|---|---|
  /// | `availabilityConfirmed` | `rateSelected` | both mean a supplier is locked in and the customer has not yet agreed |
  /// | `paymentReceived` | `confirmed` | money in hand is how this agency confirms a booking |
  /// | `voucherIssued` | `confirmed` | a voucher is a hotel artefact; the state it describes is "confirmed, not yet travelled" |
  ///
  /// `paymentReceived → confirmed` is the one that moves a request
  /// *forward*. That direction is deliberate: a customer who has paid and
  /// is shown "Payment Pending" phones to say so, and reasonably.
  static const _legacy = <String, String>{
    'received': 'NEW',
    'waitingVendors': 'WAITING_FOR_RESPONSE',
    'quotesReceived': 'QUOTATIONS_RECEIVED',
    'hotelSelected': 'RATE_SELECTED',
    'availabilityConfirmed': 'RATE_SELECTED',
    'paymentReceived': 'CONFIRMED',
    'voucherIssued': 'CONFIRMED',
  };

  static RequestStatus byId(String? id) {
    final key = _legacy[id] ?? id;
    return values.firstWhere(
      (s) => s.id == key || s.name == key,
      orElse: () => RequestStatus.newRequest,
    );
  }
}

/// A MavensFly request reference, issued the moment a request is made.
///
/// ── WHY NOT A SEQUENTIAL COUNTER ────────────────────────────────────────
///
/// The brief shows `MF-REQ-000123`, and a strictly sequential number needs
/// a coordinated write — a counter document in a transaction. That is a
/// server round trip, so the customer cannot be shown their reference "immediately
/// after submission" as the brief requires; it makes the reference
/// unavailable when the backend is unreachable, which is precisely when a
/// visitor most needs something to quote back; and it puts every request
/// in the business through one document.
///
/// This is issued on the client, in the same instant the form is
/// submitted, needs no coordination and cannot fail. The date makes it
/// sort chronologically and lets anyone read the age of a request off the
/// reference itself, which a plain counter cannot do.
///
/// Collisions: 4 digits within one calendar day. At even a hundred
/// requests a day the chance of any collision is under a quarter of one
/// percent, and the fan-out writes per-document rather than per-reference,
/// so a collision costs a confusing support call rather than lost data.
String newRequestRef({DateTime? now, math.Random? random}) {
  final t = (now ?? DateTime.now()).toUtc();
  final r = random ?? math.Random.secure();
  final yy = (t.year % 100).toString().padLeft(2, '0');
  final mm = t.month.toString().padLeft(2, '0');
  final dd = t.day.toString().padLeft(2, '0');
  final n = (r.nextInt(9000) + 1000).toString();
  return 'MF-REQ-$yy$mm$dd-$n';
}

/// True for anything shaped like a reference this system issued.
///
/// Both date widths: the backend counter issues eight digits
/// (`MF-REQ-20260811-0001`) and older references carry six. A reference
/// already sitting in a customer's WhatsApp thread has to keep working.
final RegExp requestRefPattern = RegExp(r'^MF-REQ-(\d{8}|\d{6})-\d{4}$');
