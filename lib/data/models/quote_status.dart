/// Where one supplier stands on one request.
///
/// §18 asks for a per-vendor status so the desk can see at a glance who
/// has answered and who has not. The temptation is a mutable `status`
/// field somebody remembers to update; the problem with that is it
/// drifts, and a status that lies is worse than none — an operator who
/// has been told "Responded" stops chasing.
///
/// So most of this is DERIVED from facts the system already records:
/// whether the request reached that supplier, whether a quote document
/// came back, whether they said available, and what a reviewer has since
/// decided. Only the review decision is stored, because only that is a
/// human's opinion rather than an observable event.
library;

/// A reviewer's verdict on one supplier's quote. Stored.
enum ReviewDecision {
  /// Nobody has looked yet.
  pending('pending', 'Awaiting review'),

  /// This is the one we are selling.
  approved('approved', 'Approved'),

  /// Not this one — either a competitor won, or the quote is no good.
  rejected('rejected', 'Rejected'),

  /// The supplier has been asked to quote again. §15.
  revision('revision', 'Revision requested');

  const ReviewDecision(this.id, this.label);
  final String id;
  final String label;

  static ReviewDecision byId(String? id) =>
      values.firstWhere((d) => d.id == id, orElse: () => ReviewDecision.pending);
}

/// The single line the desk reads. Derived, never stored.
enum VendorStatus {
  notSent('Not sent'),
  awaitingResponse('Sent — no reply yet'),
  notAvailable('Not available'),
  noRate('Replied, no rate'),
  rateReceived('Rate received'),
  underReview('Under review'),
  revisionRequested('Revision requested'),
  approved('Approved'),
  rejected('Rejected');

  const VendorStatus(this.label);
  final String label;

  /// True when the desk is waiting on the supplier rather than on itself.
  /// Drives the reminder schedule — there is no point reminding a
  /// supplier about a request that has already been decided.
  bool get isWaitingOnVendor =>
      this == VendorStatus.awaitingResponse ||
      this == VendorStatus.revisionRequested;
}

/// Works out where a supplier stands from what actually happened.
///
/// [delivered] is whether the fan-out reached them — a supplier with no
/// sheet endpoint and no WhatsApp number was never asked, and showing
/// them as "no reply yet" blames them for our own configuration.
///
/// [hasQuote] is whether a quote document exists at all. Everything after
/// it describes that quote.
VendorStatus vendorStatusOf({
  required bool delivered,
  required bool hasQuote,
  bool available = false,
  int rate = 0,
  ReviewDecision decision = ReviewDecision.pending,
}) {
  // A decision outranks everything: once a person has ruled on a quote,
  // that is the state, whatever the underlying numbers say.
  switch (decision) {
    case ReviewDecision.approved:
      return VendorStatus.approved;
    case ReviewDecision.rejected:
      return VendorStatus.rejected;
    case ReviewDecision.revision:
      return VendorStatus.revisionRequested;
    case ReviewDecision.pending:
      break;
  }
  if (!hasQuote) {
    return delivered ? VendorStatus.awaitingResponse : VendorStatus.notSent;
  }
  if (!available) return VendorStatus.notAvailable;
  if (rate <= 0) return VendorStatus.noRate;
  return VendorStatus.rateReceived;
}

/// How long a supplier has been left alone, for the reminder schedule.
///
/// Returns null when nothing is owed — no request sent, or the desk
/// already has its answer. Reminding a supplier about a request they
/// answered yesterday is how a procurement contact starts muting you.
Duration? overdueBy({
  required VendorStatus status,
  required DateTime? sentAt,
  required DateTime now,
}) {
  if (!status.isWaitingOnVendor || sentAt == null) return null;
  final waited = now.difference(sentAt);
  return waited.isNegative ? null : waited;
}
