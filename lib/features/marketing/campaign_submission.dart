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
class MarketingSubmission {
  const MarketingSubmission({
    required this.requestFields,
    required this.inquiryFields,
    required this.vendorDetails,
    required this.summary,
  });

  /// Merged onto the `hotelRequests` document, on top of whatever
  /// `HotelRequest.toMap()` produced.
  final Map<String, dynamic> requestFields;

  /// The CRM lead's fields — an `Inquiry` in map form.
  final Map<String, dynamic> inquiryFields;

  /// The customer's answers as the vendor should see them. Contact
  /// details and ad identifiers are deliberately absent.
  final Map<String, String> vendorDetails;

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

  // ── The vendor's view: service answers only ────────────────────────
  //
  // Contact details never reach a vendor sheet — that is a standing
  // rule in this business, and the fan-out's PII guard enforces it
  // independently. Excluding them here means the guard never has to
  // fire, rather than relying on it to catch us.
  final details = <String, String>{
    for (final f in spec.fields)
      if (v(f.key).isNotEmpty) f.label: v(f.key),
  };
  if (campaignName.isNotEmpty) details['Campaign'] = campaignName;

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
      putDate('checkIn', 'travelDate');
      putInt('adults', 'adults');
      putInt('children', 'children');
  }

  final dept = spec.department;

  // ── The procurement request ────────────────────────────────────────
  final requestFields = <String, dynamic>{
    'service': spec.serviceKey,
    // The four fields a procurement request has never carried. Without
    // `dept`, the Central Leads sheet's Assigned Department column is
    // blank for every public submission.
    'dept': dept.id,
    'source': attribution.source.isEmpty ? 'website' : attribution.source,
    'campaign': campaignName,
    if (campaignSlug.isNotEmpty) 'campaignId': campaignSlug,
    'customerName': v('name'),
    'phone': v('phone'),
    'email': v('email'),
    'notes': v('notes'),
    'details': details,
    ...typed,
    // Attribution rides on the REQUEST as well as the lead. It never
    // reaches the vendor sheet: the sheet is built from `details`.
    if (!attribution.isEmpty) 'attribution': attribution.toMap(),
  };

  // ── The CRM lead ───────────────────────────────────────────────────
  final inquiryFields = <String, dynamic>{
    'name': v('name'),
    'phone': v('phone'),
    'email': v('email'),
    'service': spec.serviceLabel,
    'dept': dept.id,
    'campaign': campaignName,
    'source': attribution.source.isEmpty ? 'website' : attribution.source,
    if (!attribution.isEmpty) 'attribution': attribution.toMap(),
    'status': 'new',
    'paymentStatus': 'pending',
    'docsStatus': 'pending',
    'handled': false,
  };

  return MarketingSubmission(
    requestFields: requestFields,
    inquiryFields: inquiryFields,
    vendorDetails: vendorSafe(details),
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
