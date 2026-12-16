/// Per-step validity for the builder's step rail (Console UX Phase 2,
/// item 10).
///
/// B6 in the plan: the rail's green check meant "you passed this
/// step", not "this step is valid" — staff filled six steps, then
/// learned step 1 was missing something. These pure functions give
/// each step a real state so the rail can show it while there is
/// still time to fix it.
///
/// IMPORTANT: this is DISPLAY state only. The save gate is unchanged
/// — `quotationReadinessChecks` in document_wiring.dart still decides
/// whether Save is on, with the same five checks. A step can read
/// "valid" here while Save stays off (e.g. a priced hotel step with
/// no customer name yet), and the save hint says why.
///
/// State meanings (the mock's rail grammar):
///   * valid — the step's own content is complete (green check).
///   * incomplete — the step has content that is started but not
///     finished, or a required piece is missing (amber ring + a
///     short reason under the label, e.g. "duration missing").
///   * todo — nothing entered yet and nothing required of this step
///     right now (numbered marker).
library;

import 'admin_quotation_models.dart';
import 'document/document_wiring.dart';

enum QuotationStepValidity { valid, incomplete, todo }

/// One step's rail state. [reason] is the short under-label text for
/// the incomplete state ('duration missing'); null otherwise.
typedef QuotationStepState = ({QuotationStepValidity validity, String? reason});

const _valid = (validity: QuotationStepValidity.valid, reason: null);
const _todo = (validity: QuotationStepValidity.todo, reason: null);

QuotationStepState _incomplete(String reason) =>
    (validity: QuotationStepValidity.incomplete, reason: reason);

/// Step 1 — Type & customer. Mirrors readiness checks 1/2/3/5: name,
/// pax, both dates, and the B2B agent pair when B2B.
QuotationStepState customerStepState({
  required QuotationHeader header,
  required QuotationClientType clientType,
}) {
  final started = header.customer.trim().isNotEmpty ||
      header.totalPax > 0 ||
      header.takeOff != null ||
      header.returnDate != null;
  if (!started) return _todo;
  if (header.customer.trim().isEmpty) return _incomplete('customer name missing');
  if (header.totalPax <= 0) return _incomplete('travellers missing');
  if (header.takeOff == null || header.returnDate == null) {
    return _incomplete('travel dates missing');
  }
  if (clientType == QuotationClientType.b2b && !quotationAgentReady(header)) {
    return _incomplete('agent details missing');
  }
  return _valid;
}

/// Step 1 — Customer: the name, and the agent when B2B.
QuotationStepState partyStepState({
  required QuotationHeader header,
  required QuotationClientType clientType,
}) {
  final b2b = clientType == QuotationClientType.b2b;
  if (header.customer.trim().isEmpty) {
    return b2b && header.agentId.isNotEmpty
        ? _incomplete('customer name missing')
        : _todo;
  }
  if (b2b && !quotationAgentReady(header)) {
    return _incomplete('agent details missing');
  }
  return _valid;
}

/// Step 2 — Travellers & dates.
QuotationStepState tripStepState(QuotationHeader header) {
  final dated = header.takeOff != null || header.returnDate != null;
  if (header.takeOff != null && header.returnDate != null) {
    return header.totalPax > 0 ? _valid : _incomplete('travellers missing');
  }
  return dated ? _incomplete('travel dates missing') : _todo;
}

/// Hotels block. Valid when at least one stay is priced; incomplete
/// when stays exist but none is priced (rate or dates missing).
/// H1 (2026-12-06): a stay whose check-out is not after check-in
/// reads incomplete even when another stay is priced — the rail
/// must not show a green check while Save is blocked on it.
QuotationStepState hotelsStepState(List<HotelLine> hotels) {
  if (hotels.isEmpty) return _todo;
  if (hotels.any(hotelLineDatesInvalid)) {
    return _incomplete('check-out must be after check-in');
  }
  if (hotels.any(hotelLineIsPriced)) return _valid;
  final anyNamed = hotels.any((h) => h.hotel.trim().isNotEmpty);
  if (!anyNamed) return _todo;
  final missingDates = hotels.any((h) => h.checkIn == null || h.checkOut == null);
  return _incomplete(missingDates ? 'stay dates missing' : 'rate missing');
}

/// Visas block. The mock's own example: a visa line with no duration
/// reads "duration missing" on the rail.
QuotationStepState visasStepState(List<VisaLine> visas) {
  if (visas.isEmpty) return _todo;
  final started = visas.any(
    (v) => v.visaType.trim().isNotEmpty || v.pax > 0 || v.rateSar > 0,
  );
  if (!started) return _todo;
  if (visas.any((v) => v.visaType.trim().isNotEmpty && v.duration.trim().isEmpty)) {
    return _incomplete('duration missing');
  }
  if (visas.any(visaLineIsPriced)) return _valid;
  return _incomplete('rate missing');
}

/// Transport & Ziyarat block.
QuotationStepState transportStepState(List<TransportLine> transport) {
  if (transport.isEmpty) return _todo;
  final started = transport.any(
    (t) => t.service.trim().isNotEmpty || t.route.trim().isNotEmpty || t.rate > 0,
  );
  if (!started) return _todo;
  if (transport.any(transportLineIsPriced)) return _valid;
  return _incomplete('rate missing');
}

/// Flights / Tours / Other block.
QuotationStepState servicesStepState(List<ServiceLine> services) {
  if (services.isEmpty) return _todo;
  final started = services.any(
    (s) => s.service.trim().isNotEmpty || s.route.trim().isNotEmpty || s.rate > 0,
  );
  if (!started) return _todo;
  if (services.any(serviceLineIsPriced)) return _valid;
  return _incomplete('rate missing');
}

/// Price summary: valid once anything is priced (the summary has real
/// figures); incomplete while every line is still unpriced.
QuotationStepState priceStepState({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) {
  final anyLine = hotels.isNotEmpty ||
      visas.isNotEmpty ||
      transport.isNotEmpty ||
      services.isNotEmpty;
  if (!anyLine) return _todo;
  final anyPriced = hotels.any(hotelLineIsPriced) ||
      visas.any(visaLineIsPriced) ||
      transport.any(transportLineIsPriced) ||
      services.any(serviceLineIsPriced);
  return anyPriced ? _valid : _incomplete('no priced lines yet');
}

/// Payments & review: valid exactly when the (unchanged) save gate
/// passes; otherwise the first missing readiness label, shortened.
QuotationStepState reviewStepState(List<({String label, bool ok})> readiness) {
  final missing = readiness.where((r) => !r.ok).toList();
  if (missing.isEmpty) return _valid;
  // Before anything is entered the review step is simply upcoming.
  final anyOk = readiness.any((r) => r.ok);
  if (!anyOk) return _todo;
  return _incomplete('${missing.first.label} missing'.toLowerCase());
}
