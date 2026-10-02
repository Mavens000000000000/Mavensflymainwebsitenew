/// One marketing-form answer set, turned into the three shapes the rest
/// of the system already expects.
///
/// ── THE THREE GAPS THIS CLOSES ─────────────────────────────────────────
///
/// 1. THE PUBLIC HOTEL AND TRANSPORT FORMS WRITE NO CRM LEAD AT ALL.
///    `submitProcurementRequest` takes an optional `deferred` callback
///    that writes the CRM mirror, and only `flight_inquiry_section.dart`
///    passes one. A hotel enquiry from the website lands in Procurement
///    and is invisible in Leads & CRM. Here the CRM half is not
///    optional — it is part of the composition.
///
/// 2. A PROCUREMENT REQUEST CARRIES NO `dept`, `source`, `campaign` OR
///    `requestRef`. `HotelRequest.toMap()` writes none of them, so the
///    Central Leads master sheet's "Assigned Department" column
///    (central-leads.js reads `d.dept`) is blank for every public
///    submission ever made.
///
/// 3. ATTRIBUTION IS STAMPED ONLY ON THE CRM HALF. `submitInquiry`
///    applies it; the procurement request gets nothing. The Saudia spec
///    asks for exactly this in §8 and it was never implemented.
///
/// ── AND ONE HAZARD IT AVOIDS ───────────────────────────────────────────
///
/// A Meta campaign / ad-set / ad id is a 15-digit number. The Gateway's
/// PII guard reads any long digit run as a phone number and REFUSES THE
/// ENTIRE VENDOR ROW — a request accepted from the public page then
/// reaches nobody, silently. `vendor-row.js` already documents this and
/// works around it by sending a campaign NAME instead of the raw tag.
///
/// So this composer produces the vendor-facing map separately, and
/// [vendorDetails] never carries an ad-platform identifier. Attribution
/// lives on the request document, which the sheet does not mirror.
library;

import '../../core/marketing/attribution.dart';
import 'campaign_form_spec.dart';

/// What a submission becomes.
///
/// This used to carry a third member, `inquiryFields` — a complete CRM
/// field map, of which exactly one key was ever read, because the form
/// builds a typed `Inquiry` and not a map. A map nobody can use is a map
/// that drifts out of step with the model in silence, and it had: it
/// carried `attribution`, which the lead then went on not to receive.
/// The CRM half is exposed as the typed values the form actually passes.
class MarketingSubmission {
  const MarketingSubmission({
    required this.requestFields,
    required this.formAnswers,
    required this.attributionMap,
    required this.leadSource,
    required this.leadDept,
    required this.leadService,
    required this.summary,
  });

  /// Merged onto the `hotelRequests` document, on top of whatever
  /// `HotelRequest.toMap()` produced.
  final Map<String, dynamic> requestFields;

  /// The customer's answers keyed by the question they were asked, for
  /// the CRM lead and the Central Leads register. Contact details are
  /// absent by construction.
  final Map<String, String> formAnswers;

  /// The raw arrival — utm map, click id, referrer, landing path. Empty
  /// for an organic visit.
  final Map<String, dynamic> attributionMap;

  /// One of `kLeadSources`.
  final String leadSource;

  /// Department id for both halves of the submission.
  final String leadDept;

  /// The free-text service the CRM shows, e.g. "Air Ticketing".
  final String leadService;

  /// A one-line human digest, for the desk and the confirmation.
  final String summary;
}

/// True when a value looks like an advertising-platform identifier.
///
/// Meta campaign, ad-set and ad ids are 15-16 digit numbers, and the
/// Gateway's PII guard reads a long digit run as a phone number and
/// rejects the whole row. Google's are similar. Rather than enumerate
/// platforms, this asks the question the guard asks: is this mostly a
/// long run of digits?
///
/// Deliberately generous — a false positive costs one vendor-sheet cell
/// of context, a false negative costs the entire request.
bool looksLikeAdPlatformId(String value) {
  final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 11) return false;
  // A date range like "2026-09-01 to 2026-09-15" is 16 digits but is
  // mostly separators and letters; an id is nearly all digits.
  return digits.length >= value.replaceAll(RegExp(r'\s'), '').length - 2;
}

/// Strips anything that would make the Gateway refuse the row.
Map<String, String> vendorSafe(Map<String, String> details) => {
      for (final e in details.entries)
        if (!looksLikeAdPlatformId(e.value)) e.key: e.value,
    };

/// Composes one submission.
///
/// [answers] are the raw form values keyed by [FormFieldSpec.key].
/// [campaignSlug] is the `marketingPages` doc id — the key the backend
/// forks vendor routing on. [campaignName] is the human label, and the
/// ONLY campaign string safe to put in front of a vendor.
MarketingSubmission composeMarketingSubmission({
  required MarketingFormSpec spec,
  required Map<String, String> answers,
  String campaignSlug = '',
  String campaignName = '',
  Attribution attribution = const Attribution(),
  DateTime? now,
}) {
  String v(String k) => (answers[k] ?? '').trim();
  int? n(String k) {
    final raw = v(k);
    if (raw.isEmpty) return null;
    return int.tryParse(raw);
  }

  // ── The service answers, twice, because two readers need two keys ──
  //
  // Contact details never reach a vendor sheet — that is a standing
  // rule in this business, and the fan-out's PII guard enforces it
  // independently. Iterating `spec.fields` rather than `spec.allFields`
  // leaves name/phone/email out by construction, so the guard never has
  // to fire rather than being relied on to catch us.
  //
  // ── AND WHY THERE ARE TWO MAPS ─────────────────────────────────────
  //
  // There used to be one, keyed by the human LABEL, and that quietly
  // hollowed out every vendor row. `vendor-row.js` builds a supplier's
  // requirements by field KEY — `pick(d, "roomType")`, `d.makkahNights`,
  // `pick(d, "cabin")` — so a map keyed "Room type" and "Nights in
  // Makkah" resolved to nothing. Room type, meal plan, star rating,
  // preferred hotel, hotel category and both visa/transport flags all
  // arrived blank. Worse than blank: `emptyRequirementPayload` did not
  // catch it, because adults, children and the dates ARE top-level and
  // populated — so the fan-out reported the delivery a success and the
  // supplier quoted against a row missing half the question.
  //
  // The labels are not junk though. The Central Leads register flattens
  // them into its Requirements column and the CRM lead dialog renders
  // them verbatim, and both want the words the customer was actually
  // shown. `flatRequirements` in central-leads.js already walks a
  // `formAnswers` map by name — the server side was built for this and
  // nothing had ever populated it.
  //
  // So: keys for the machines, labels for the people, one source.
  final details = <String, String>{
    for (final f in spec.fields)
      if (v(f.key).isNotEmpty) f.key: v(f.key),
  };
  final formAnswers = <String, String>{
    for (final f in spec.fields)
      if (v(f.key).isNotEmpty) f.label: v(f.key),
  };
  if (campaignName.isNotEmpty) formAnswers['Campaign'] = campaignName;

  // ── The typed fields the desk and its summary read ─────────────────
  //
  // Written as real values, not defaults. A field the customer left
  // blank stays absent, so `hasCheckIn` / `hasRooms` / `hasPax` stay
  // false and the desk summary drops the segment instead of printing
  // "1 Jan" or "1 rooms" — the exact defect that put hotel vocabulary
  // on an air-ticket request.
  final typed = <String, dynamic>{};
  void putDate(String field, String key) {
    final parsed = DateTime.tryParse(v(key));
    if (parsed != null) typed[field] = parsed.toUtc().toIso8601String();
  }
  void putInt(String field, String key) {
    final parsed = n(key);
    if (parsed != null) typed[field] = parsed;
  }

  // EVERY service, or the desk invents the rest: the base document the
  // form spreads underneath this map carries HotelRequest's defaults
  // (2 adults, 1 room, check-out 1 Jan 2000) for any key the composer
  // does not set, and until this switch covered visa, transport, tour,
  // hajj and group tickets a visa lead for six applicants read "2
  // applicants" on the desk and on the Central Leads register.
  switch (spec.serviceKey) {
    case 'hotel':
      putDate('checkIn', 'checkIn');
      putDate('checkOut', 'checkOut');
      putInt('rooms', 'rooms');
      putInt('adults', 'adults');
      putInt('children', 'children');
    case 'flight':
      putDate('checkIn', 'departDate');
      putDate('checkOut', 'returnDate');
      putInt('adults', 'adults');
      putInt('children', 'children');
    case 'umrah':
    case 'tour':
      putDate('checkIn', 'travelDate');
      putInt('adults', 'adults');
      putInt('children', 'children');
    case 'visa':
    case 'transport':
    case 'hajj':
      putDate('checkIn', 'travelDate');
      putInt('adults', 'pax');
    case 'groupTicket':
      putDate('checkIn', 'travelDate');
      putDate('checkOut', 'returnDate');
      putInt('adults', 'seatsNeeded');
  }

  final dept = spec.department;
  // A visitor who lands on one of our own /promo/ pages with no ad tags
  // — a WhatsApp forward, which is most of this market — is still a
  // campaign lead, not "Website (no ad)". Attribution treats a tagless
  // arrival as empty and stamps nothing, so the campaign slug is what
  // says where they came from.
  final leadSource = !attribution.isEmpty
      ? attribution.source
      : campaignSlug.isNotEmpty
          ? 'campaign'
          : 'website';

  // ── The procurement request ────────────────────────────────────────
  final requestFields = <String, dynamic>{
    'service': spec.serviceKey,
    // The four fields a procurement request has never carried. Without
    // `dept`, the Central Leads sheet's Assigned Department column is
    // blank for every public submission.
    'dept': dept.id,
    'source': leadSource,
    'campaign': campaignName,
    if (campaignSlug.isNotEmpty) 'campaignId': campaignSlug,
    'customerName': v('name'),
    'phone': v('phone'),
    // Lower-cased: the My Account hub matches on the token's email,
    // which Firebase normalises to lower case.
    'email': v('email').toLowerCase(),
    'notes': v('notes'),
    // `vendorSafe` here rather than nowhere. This map is spread into the
    // vendor row builders server-side, so it is the one path where an
    // ad-platform id in an answer would make the Gateway's PII guard
    // read a 15-digit run as a phone number and refuse the ENTIRE row —
    // a request accepted from the public page then reaching nobody,
    // silently. The guard was written for this and was never applied to
    // anything.
    'details': vendorSafe(details),
    'formAnswers': formAnswers,
    ...typed,
    // Attribution rides on the REQUEST as well as the lead. It never
    // reaches the vendor sheet: the sheet is built from `details`.
    if (!attribution.isEmpty) 'attribution': attribution.toMap(),
  };

  return MarketingSubmission(
    requestFields: requestFields,
    formAnswers: formAnswers,
    attributionMap: attribution.isEmpty ? const {} : attribution.toMap(),
    leadSource: leadSource,
    leadDept: dept.id,
    leadService: spec.serviceLabel,
    summary: _summarise(spec, answers),
  );
}

String _summarise(MarketingFormSpec spec, Map<String, String> answers) {
  String v(String k) => (answers[k] ?? '').trim();
  final parts = <String>[];
  void add(String s) {
    if (s.trim().isNotEmpty) parts.add(s.trim());
  }

  switch (spec.serviceKey) {
    case 'hotel':
      add(v('city'));
      add(v('hotelName'));
      final rooms = v('rooms');
      if (rooms.isNotEmpty) add('$rooms room${rooms == '1' ? '' : 's'}');
    case 'flight':
      final from = v('from'), to = v('to');
      if (from.isNotEmpty && to.isNotEmpty) add('$from › $to');
      add(v('cabin'));
    case 'umrah':
      add(v('packageTier'));
      final mk = v('makkahNights'), md = v('madinahNights');
      if (mk.isNotEmpty || md.isNotEmpty) {
        add('${mk.isEmpty ? '0' : mk}N Makkah · '
            '${md.isEmpty ? '0' : md}N Madinah');
      }
  }
  final pax = (int.tryParse(v('adults')) ?? 0) +
      (int.tryParse(v('children')) ?? 0);
  if (pax > 0) add('$pax pax');
  return parts.isEmpty ? spec.serviceLabel : parts.join(' · ');
}
