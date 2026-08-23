/// What actually happened to a request, in two words a desk can sort by.
///
/// ── WHY THIS EXISTS ────────────────────────────────────────────────────
///
/// The procurement board rendered every one of these states as a pill in
/// the `trailing` of a `ListTile`: NO VENDOR MATCHED, HELD, PIPELINE OFF,
/// DELIVERY FAILED, EMAILED, EMAIL FAILED, WHATSAPP OK, WHATSAPP FAILED —
/// plus a quotes chip, a send button, a repair button and a retry button.
/// All of it competing for whatever width was left after the customer's
/// name.
///
/// Two problems with that, and only one of them is layout.
///
/// The layout problem: on anything narrower than a wide desktop the row
/// runs out of room and the state — the whole point of the board — is
/// the first thing to go.
///
/// The real problem: **a state you cannot sort by is a state you have to
/// hunt for.** "Show me everything that failed to reach a supplier" was a
/// scroll-and-squint exercise across four hundred rows. As a column it is
/// one click on a header.
///
/// So the derivation moves here, out of the widget: pure, named, tested,
/// and usable as a column's text, its sort key and its exported value at
/// the same time.
library;

import '../../data/models/hotel_procurement.dart';

/// A state with a label to show, a tone to colour it, and a rank to sort
/// it by. Rank is deliberate: sorting ascending puts the things that
/// need a human FIRST, which is what a board is for.
class RequestState {
  const RequestState(this.label, this.tone, this.rank, {this.detail = ''});

  final String label;
  final RequestTone tone;

  /// Lower sorts first. Broken before waiting before done.
  final int rank;

  /// The tooltip — why this state, and what to do about it.
  final String detail;

  @override
  String toString() => label;
}

enum RequestTone { bad, warn, good, quiet }

/// Did this request reach any supplier, and if not, why not?
///
/// The order of these checks is the order of the old widget's `if`
/// chain, deliberately — this is a move, not a redesign of the meaning.
RequestState requestPipelineState(HotelRequest r) {
  if (r.fanoutNoVendor) {
    return const RequestState(
      'NO VENDOR MATCHED',
      RequestTone.bad,
      0,
      detail: 'The fan-out ran and not one configured vendor matched '
          'this service. Add or tick a vendor, then send.',
    );
  }
  if (r.fanoutHeld == 'pipeline off') {
    return const RequestState(
      'PIPELINE OFF',
      RequestTone.quiet,
      3,
      detail: 'Held: the pipeline for this service is switched off.',
    );
  }
  if (r.fanoutHeld.isNotEmpty) {
    return RequestState(
      'HELD',
      RequestTone.warn,
      1,
      detail: r.fanoutHeld == 'missing required fields'
          ? 'Held — missing: ${r.fanoutMissing.join(', ')}. Fill them, '
              'then send.'
          : 'Held: ${r.fanoutHeld}.',
    );
  }
  // "It ran and nothing accepted the row" is a different, louder fact
  // from "it has not run" — and it was the one that used to read as
  // silence.
  if (r.fanoutFailed && r.fanoutDelivered == 0) {
    return const RequestState(
      'DELIVERY FAILED',
      RequestTone.bad,
      0,
      detail: 'The fan-out ran but no supplier sheet accepted the row. '
          'Fix the endpoint or token, then resend.',
    );
  }
  if (r.fanoutDelivered > 0) {
    return RequestState(
      'DELIVERED ${r.fanoutDelivered}',
      RequestTone.good,
      4,
      detail: '${r.fanoutDelivered} supplier sheet'
          '${r.fanoutDelivered == 1 ? '' : 's'} accepted the row.',
    );
  }
  if (r.fanoutDone) {
    // Ran, not held, nothing delivered, not flagged failed. Rare, and
    // saying "delivered 0" out loud beats an empty cell.
    return const RequestState('DELIVERED 0', RequestTone.warn, 1,
        detail: 'The fan-out ran and delivered to nobody.');
  }
  return const RequestState('NOT SENT', RequestTone.quiet, 2,
      detail: 'The fan-out has not run for this request yet.');
}

/// Did the CUSTOMER get their quotation — by email, by WhatsApp, or not
/// at all?
///
/// Written by the server on approval. A quotation that silently never
/// reached the customer is not a state this desk may be in, so "no
/// attempt yet" and "attempted and failed" are different answers.
RequestState requestDeliveryState(HotelRequest r) {
  final hasEmail = r.emailStatus.isNotEmpty;
  final hasWa = r.waStatus.isNotEmpty;
  if (!hasEmail && !hasWa) {
    return const RequestState('—', RequestTone.quiet, 3,
        detail: 'No customer delivery attempted yet.');
  }
  final emailOk = r.emailStatus['ok'] == true;
  final waOk = r.waStatus['ok'] == true;
  final failed = [
    if (hasEmail && !emailOk) 'email',
    if (hasWa && !waOk) 'WhatsApp',
  ];
  if (failed.isNotEmpty) {
    return RequestState(
      '${failed.join(' + ').toUpperCase()} FAILED',
      RequestTone.bad,
      0,
      detail: [
        if (hasEmail && !emailOk) 'Email failed: ${r.emailStatus['error']}',
        if (hasWa && !waOk) 'WhatsApp failed: ${r.waStatus['error']}',
      ].join('  ·  '),
    );
  }
  final sent = [
    if (hasEmail) 'EMAILED',
    if (hasWa) 'WHATSAPP',
  ];
  return RequestState(
    sent.join(' + '),
    RequestTone.good,
    4,
    detail: [
      if (hasEmail) 'Quotation emailed via ${r.emailStatus['via']}',
      if (hasWa) 'Quotation sent on WhatsApp',
    ].join('  ·  '),
  );
}

/// Whether anything about this request is asking for a human.
///
/// One predicate rather than four scattered conditions, so a "needs
/// attention" filter and the row's own emphasis cannot disagree.
bool requestNeedsAttention(HotelRequest r) =>
    requestPipelineState(r).tone == RequestTone.bad ||
    requestDeliveryState(r).tone == RequestTone.bad;
