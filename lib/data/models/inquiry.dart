import '../../core/marketing/attribution.dart';
import 'procurement.dart';

/// Firestore dates arrive in three shapes (Timestamp, ISO string,
/// millis int): the web console and `FieldValue.serverTimestamp()`
/// both write real Timestamps, while `toMap()` writes ISO strings.
/// Never cast a date field to String first — a Timestamp cast throws
/// `type 'Timestamp' is not a subtype of type 'String?'` and kills
/// the whole list that maps through `fromMap` (same class as the
/// staff-list crash, web admin, 2026-11-16). Same shape as the `_dt`
/// helper in the staff app (`lib/models/staff_member.dart`, REG-015,
/// 2026-11-11) and in `cms_models.dart` / `booking.dart`. Uses dynamic
/// dispatch on `millisecondsSinceEpoch` so this file needs no
/// `cloud_firestore` import.
DateTime? _dt(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  try {
    final ms = (v as dynamic).millisecondsSinceEpoch as int;
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  } catch (_) {}
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v).toLocal();
  return null;
}

/// A customer inquiry (contact/lead form submission or manual CRM entry).
class Inquiry {
  /// [requestRef] is issued here rather than by each of the twenty-odd
  /// forms that build an Inquiry, so no form can forget to.
  ///
  /// `null` — the default — means "this is a new submission, give it a
  /// reference". An explicit empty string means "this record genuinely has
  /// none", which is what [Inquiry.fromMap] passes for the inquiries filed
  /// before references existed. The distinction matters: if `fromMap`
  /// minted one, an old lead would show a different, invented reference
  /// every time the admin list rebuilt.
  Inquiry({
    this.id = '',
    String? requestRef,
    required this.name,
    required this.phone,
    required this.message,
    this.email = '',
    this.city = '',
    this.service = '',
    this.campaign = '',
    this.source = 'website',
    this.attribution = const {},
    this.campaignId = '',
    this.formAnswers = const {},
    this.packageId,
    this.packageTitle,
    this.handled = false,
    this.createdAt,
    this.dept = 'sales',
  }) : requestRef = requestRef ?? newRequestRef();

  /// CRM routing department (see Department ids in cms_models.dart).
  final String dept;

  /// MF-REQ-… — the reference the customer is shown and quotes back.
  /// Empty only on records created before references existed.
  final String requestRef;

  final String id;
  final String name;
  final String phone;
  final String email;
  final String city;

  /// Required service, e.g. "Umrah 15-day", "Turkey visa".
  final String service;

  /// Marketing campaign name (Meta ads etc.) — empty for organic.
  final String campaign;

  /// One of `kLeadSources` (core/marketing/attribution.dart) — a fixed
  /// vocabulary, because "fb", "FB Ads", "facebook" and "Meta" are one
  /// source and a report that treats them as four is not a report.
  ///
  /// Stamped by `submitInquiry` from the first-touch attribution unless
  /// the caller set it deliberately.
  final String source;

  /// The rest of the arrival: the raw utm_* map, the ad platform's click
  /// id, the referring host and the page they landed on.
  ///
  /// Kept beside `source`/`campaign` rather than folded into them so a
  /// report can group by medium or by creative without re-parsing a
  /// string somebody concatenated. Empty for an organic visit.
  final Map<String, dynamic> attribution;

  /// The campaign SLUG — the `marketingPages` document id — when this
  /// lead came from a landing page.
  ///
  /// Distinct from [campaign], which is the human display tag. The slug
  /// is the routing key: `loadCampaignRouting` looks up
  /// `campaignRouting/{slug}` by it, and a lead without it is a lead the
  /// fan-out cannot route. It was written onto the procurement request
  /// and NOT onto the CRM lead, so a campaign's configured department
  /// and its "assign to this person" both applied to a document Leads &
  /// CRM never reads — the admin panel promised routing that, on the
  /// half anyone looked at, silently did nothing.
  final String campaignId;

  /// The campaign form's answers, keyed by the QUESTION as the customer
  /// was asked it — "Room type", "Nights in Makkah".
  ///
  /// Human-keyed on purpose. This is the display copy: the lead dialog
  /// renders it verbatim and the Central Leads register flattens it into
  /// Requirements, and both want the words a person recognises. The
  /// machine-keyed twin lives on the procurement request's `details`,
  /// where the vendor row builders look up field keys.
  final Map<String, String> formAnswers;

  final String message;
  final String? packageId;
  final String? packageTitle;
  final bool handled;
  final DateTime? createdAt;

  Map<String, dynamic> toMap() => {
        'requestRef': requestRef,
        'name': name,
        'phone': phone,
        'email': email,
        'city': city,
        'service': service,
        'campaign': campaign,
        'source': source,
        if (attribution.isNotEmpty) 'attribution': attribution,
        // Absent rather than empty when there is no campaign: the
        // fan-out reads `d.campaignId || ""` either way, and an empty
        // string on every organic lead is a field that means nothing.
        if (campaignId.isNotEmpty) 'campaignId': campaignId,
        if (formAnswers.isNotEmpty) 'formAnswers': formAnswers,
        'message': message,
        'packageId': packageId,
        'packageTitle': packageTitle,
        'handled': handled,
        'dept': dept,
        'status': 'new',
        'paymentStatus': 'pending',
        'docsStatus': 'pending',
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory Inquiry.fromMap(String id, Map<String, dynamic> map) => Inquiry(
        id: id,
        requestRef: map['requestRef'] as String? ?? '',
        name: map['name'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        email: map['email'] as String? ?? '',
        city: map['city'] as String? ?? '',
        service: map['service'] as String? ?? '',
        campaign: map['campaign'] as String? ?? '',
        source: map['source'] as String? ?? 'website',
        attribution:
            Map<String, dynamic>.from(map['attribution'] as Map? ?? const {}),
        campaignId: map['campaignId'] as String? ?? '',
        formAnswers: {
          for (final e in (map['formAnswers'] as Map? ?? const {}).entries)
            '${e.key}': '${e.value}',
        },
        message: map['message'] as String? ?? '',
        packageId: map['packageId'] as String?,
        packageTitle: map['packageTitle'] as String?,
        handled: map['handled'] as bool? ?? false,
        createdAt: _dt(map['createdAt']),
      );
}

/// Stamps a lead with where the visitor came from.
///
/// ── TWO QUESTIONS, AND CONFLATING THEM LOST EVERY PAID LEAD ────────────
///
/// This used to ask one question — "did the caller already know?" — and
/// on a yes it returned the lead untouched, attribution and all. That is
/// right for one half of the job and wrong for the other.
///
/// The LABELS — `source` and `campaign` — are a claim about who this lead
/// belongs to, and the caller may genuinely know better. A staff member
/// typing a walk-in into the console must not be relabelled `google-ads`
/// because that browser once clicked an ad. So they are still stamped
/// only when the caller left them at their defaults. That guard was
/// correct and is unchanged.
///
/// The EVIDENCE — the raw `utm_*` map, the ad platform's click id, the
/// referring host, the landing path — is not a claim. It is what the
/// browser arrived carrying, and it stays true whatever the lead ends up
/// labelled. Throwing it away because a campaign was named discarded it
/// for precisely the leads that were PAID FOR: every campaign submission
/// sets `campaign` and a non-`website` `source`, so both guards fired
/// together and `Lead.attribution` — and the attribution panel built to
/// read it — was empty on the only leads that had any.
///
/// So: labels stay narrow, evidence is always attached. An attribution
/// the caller supplied itself still wins; nothing is overwritten.
Inquiry withAttribution(Inquiry inquiry, Attribution a) {
  if (a.isEmpty) return inquiry;

  final callerNamedIt =
      inquiry.source != 'website' || inquiry.campaign.isNotEmpty;
  // Nothing to add: the caller labelled it AND already carries the raw
  // arrival. Returning the same object keeps this a no-op.
  if (callerNamedIt && inquiry.attribution.isNotEmpty) return inquiry;

  return Inquiry(
    id: inquiry.id,
    // Preserved rather than re-minted: this record already has the
    // reference the customer was shown.
    requestRef: inquiry.requestRef,
    name: inquiry.name,
    phone: inquiry.phone,
    message: inquiry.message,
    email: inquiry.email,
    city: inquiry.city,
    service: inquiry.service,
    campaign: callerNamedIt ? inquiry.campaign : a.campaign,
    source: callerNamedIt ? inquiry.source : a.source,
    attribution:
        inquiry.attribution.isNotEmpty ? inquiry.attribution : a.toMap(),
    campaignId: inquiry.campaignId,
    formAnswers: inquiry.formAnswers,
    packageId: inquiry.packageId,
    packageTitle: inquiry.packageTitle,
    handled: inquiry.handled,
    createdAt: inquiry.createdAt,
    dept: inquiry.dept,
  );
}
