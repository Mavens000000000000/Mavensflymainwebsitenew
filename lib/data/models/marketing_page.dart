/// Marketing Pages CMS — one campaign page, fully data-driven.
///
/// A campaign is a Firestore document, never code: the marketing team
/// edits copy, prices, dates, CTAs and SEO from the admin; the public
/// renderer (lib/features/marketing/campaign_screen.dart) draws
/// whatever is PUBLISHED. Draft edits live beside the published
/// snapshot so one accidental edit can never destroy a live campaign —
/// Publish is the only thing that copies draft over published.
///
/// States: draft -> (scheduled) -> published -> paused/expired ->
/// archived. Nothing here deletes; archive is the destructive-most act
/// and restore undoes it.
library;

import '../../features/marketing/campaign_form_spec.dart';

/// Defensive readers for campaign document values.
///
/// A campaign document is written by more than one hand — this client
/// (ISO strings), server endpoints, older editors, console edits — so
/// a field's stored TYPE is not a contract. The live Saudi promo doc
/// carries `updatedAt` as a Firestore Timestamp while toMap writes an
/// ISO string; a bare `as String?` cast on it threw inside the list
/// stream, and the Marketing Pages screen reported a connection
/// problem for what was a type problem. These coerce instead of
/// casting, and well-formed values pass through unchanged.
String _str(Object? v, [String fallback = '']) =>
    v == null ? fallback : (v is String ? v : v.toString());

DateTime? _date(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  // Firestore Timestamp, duck-typed so this model imports no Firebase.
  try {
    final d = (v as dynamic).toDate();
    if (d is DateTime) return d;
  } catch (_) {}
  return DateTime.tryParse(v.toString());
}

/// ISO text for the fields kept as strings (CampaignConfig's window
/// pair, routing's lastSyncAt): a Timestamp-stored value converts to
/// the same instant as ISO instead of crashing the parse.
String _iso(Object? v) {
  if (v is String) return v;
  final d = _date(v);
  return d == null ? '' : d.toUtc().toIso8601String();
}

int _int(Object? v) =>
    v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? 0);

double _double(Object? v) =>
    v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

List<dynamic> _list(Object? v) => v is List ? v : const [];

class MarketingPage {
  const MarketingPage({
    this.id = '',
    required this.slug,
    required this.internalName,
    this.status = 'draft',
    this.startAt,
    this.endAt,
    this.draft = const {},
    this.published = const {},
    this.campaign,
    this.routing,
    this.form,
    this.serviceKey = '',
    this.seo = const {},
    this.views = 0,
    this.waClicks = 0,
    this.leads = 0,
    this.createdBy = '',
    this.updatedAt,
  });

  final String id;

  /// Public URL: /promo/{slug}. Stable — changing it breaks ad links.
  final String slug;
  final String internalName;

  /// draft | scheduled | published | paused | expired | archived
  final String status;
  final DateTime? startAt;
  final DateTime? endAt;

  /// The content being edited. See [contentKeys] for the vocabulary.
  final Map<String, dynamic> draft;

  /// The content the public page renders. Only Publish writes this.
  final Map<String, dynamic> published;

  /// Structured campaign sections (hero, booking window, B2B tiers,
  /// passport-in-advance, payment terms, FAQ). Null = the document has
  /// no campaign block yet; the renderer falls back to the built-in
  /// seed for the Saudi promo slug and to safe empties elsewhere.
  final CampaignConfig? campaign;

  /// Procurement identity: category, vendor routing, campaign sheet.
  ///
  /// NOT persisted on this document and NOT part of [toMap]. This
  /// document is publicly readable by slug — the ad link fetches it —
  /// so the supplier panel behind a promotional fare would be
  /// world-readable if it lived here. It is stored in the staff-only
  /// `campaignRouting/{slug}` collection instead, and merely carried
  /// in memory alongside the page it belongs to.
  final CampaignRouting? routing;

  /// THE QUESTIONS THIS PAGE ASKS — as data on the document.
  ///
  /// Until this field existed, the form was `const` Dart in
  /// `campaign_form_spec.dart`: one spec per service, identical on every
  /// campaign selling that service, and changeable only by a deploy.
  /// Everything the admin could edit — 15 keys on this document and 41
  /// on the campaign block — was copy, colour, dates and SEO. Not one
  /// was a form field. So "let marketing add a question, drop one,
  /// reorder them or reword a label" was never a missing button; it was
  /// a missing place to put the answer.
  ///
  /// Null means "use the built-in spec for [serviceKey]", which is what
  /// every existing campaign does and keeps doing. Saving the form
  /// builder writes the current spec out in full, so the campaign stops
  /// tracking the default from that moment — deliberately: an admin who
  /// has reworded a question does not want a later code change to
  /// silently reword it back.
  ///
  /// It belongs on THIS document rather than `campaignRouting/{slug}`
  /// because the public page has to read it, and this document is the
  /// one the ad click can fetch. That is safe in a way routing is not:
  /// the questions are shown to every visitor by definition, while the
  /// supplier panel behind a promotional fare is not.
  final MarketingFormSpec? form;

  /// WHICH SERVICE THIS CAMPAIGN SELLS — the public half of
  /// [CampaignRouting.serviceKey], and the only part of routing that is
  /// safe in the open.
  ///
  /// The public page has to know it: it decides which form the visitor
  /// is asked to fill in, and getting it wrong is how an Umrah campaign
  /// came to ask for a cabin class. It cannot read `campaignRouting/`
  /// — that document is staff-only and must stay that way, because it
  /// names the suppliers behind a promotional fare. But "hotel" reveals
  /// nothing a visitor cannot see from the page itself.
  ///
  /// So the value is mirrored here, and the editor writes BOTH copies
  /// from one expression inside one atomic batch (see `_save` in
  /// admin_marketing.dart, guarded by campaign_service_key_test.dart).
  /// Empty means a page saved before this field existed; the renderer
  /// then keeps its historic behaviour rather than guessing.
  final String serviceKey;

  /// title, description, canonical, ogTitle, ogDescription, ogImage,
  /// noindex (bool), keywords.
  final Map<String, dynamic> seo;

  final int views;
  final int waClicks;
  final int leads;
  final String createdBy;
  final DateTime? updatedAt;

  /// Whether the public page should render right now: published, and
  /// inside the campaign window when one is set.
  ///
  /// NOTHING flips `status` when a window closes — there is no server
  /// cron for it, whatever this comment used to claim. An expired
  /// campaign keeps `status: 'published'` for ever and is hidden only
  /// by this getter, which means every reader has to apply the window
  /// itself. The build-time prerenderer did not, and served an expired
  /// campaign's fare in its crawlable HTML and its splash; it applies
  /// the same rule now (tool/seo/promo.mjs).
  bool get liveNow {
    if (status != 'published') return false;
    final now = DateTime.now();
    if (startAt != null && now.isBefore(startAt!)) return false;
    if (endAt != null && now.isAfter(endAt!)) return false;
    return true;
  }

  double get conversionRate => views == 0 ? 0 : leads / views;

  // ── The page's SEO identity, as the BUILD will publish it ──────────
  //
  // The prerenderer (tool/seo/promo.mjs) derives a title and a
  // description for every published campaign, falling back through the
  // same chain twice: explicit SEO field → campaign content → a
  // generic sentence. The build's meta check then FAILS the whole
  // deploy if two routes share either string.
  //
  // Duplicate copies `seo` verbatim, so duplicate-then-publish
  // guarantees that collision — a red pipeline, with the cause named
  // in a CI log nobody on the marketing side reads. The admin needs
  // the same two strings to refuse the publish first, which means it
  // needs the same derivation.
  //
  // Two implementations of one rule is the drift this codebase keeps
  // paying for, so both read the SAME committed fixture in their
  // tests: tool/seo/campaign-seo-fixture.json. Change one side and its
  // own test fails.

  /// The `<title>` the prerenderer will publish for this page.
  String get seoTitleEffective {
    final explicit = _str(seo['title']).trim();
    if (explicit.isNotEmpty) return explicit;
    final hero = (campaign?.heroTitle ?? '').trim();
    final base = hero.isNotEmpty
        ? hero
        : (internalName.trim().isNotEmpty
            ? internalName.trim()
            : 'MavensFly Promotion');
    return '$base | MavensFly';
  }

  /// The meta description the prerenderer will publish for this page.
  String get seoDescriptionEffective {
    final explicit = _str(seo['description']).trim();
    if (explicit.isNotEmpty) return explicit;
    final hero = (campaign?.heroSubtitle ?? '').trim();
    if (hero.isNotEmpty) return hero;
    return 'A MavensFly Travel & Tours promotional campaign.';
  }

  /// Whether the published page will ask search engines to index it.
  ///
  /// New campaigns default to hidden-from-search because an indexable
  /// page that nothing links to fails the build's orphan check
  /// (tool/seo). Publish does NOT check this: an existing page with the
  /// switch off publishes, and the deploy is what fails. READ BY NOTHING
  /// in the console today — the default is set at creation, and this
  /// getter exists for the day Publish refuses.
  bool get indexable => seo['noindex'] != true;

  Map<String, dynamic> toMap() => {
        'slug': slug,
        'internalName': internalName,
        'status': status,
        'startAt': startAt?.toUtc().toIso8601String(),
        'endAt': endAt?.toUtc().toIso8601String(),
        'draft': draft,
        'published': published,
        // Omitted when null so a merge-write from an older editor can
        // never blank an existing campaign block.
        if (campaign != null) 'campaign': campaign!.toMap(),
        // Omitted when null so a merge-write from an editor that does
        // not know about the form builder can never blank a form
        // somebody customised.
        if (form != null) 'form': form!.toMap(),
        // Public mirror of the routing service key. Written here so the
        // landing page can pick its form without reading the staff-only
        // routing document. Omitted when empty so a merge-write can
        // never blank a key an older editor did not know about.
        if (serviceKey.isNotEmpty) 'serviceKey': serviceKey,
        'seo': seo,
        'views': views,
        'waClicks': waClicks,
        'leads': leads,
        'createdBy': createdBy,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };

  factory MarketingPage.fromMap(String id, Map<String, dynamic> m) =>
      MarketingPage(
        id: id,
        slug: _str(m['slug'], id),
        internalName: _str(m['internalName']),
        status: _str(m['status'], 'draft'),
        startAt: _date(m['startAt']),
        endAt: _date(m['endAt']),
        draft: _map(m['draft']),
        published: _map(m['published']),
        campaign: m['campaign'] is Map
            ? CampaignConfig.fromMap(_map(m['campaign']))
            : null,
        form: MarketingFormSpec.fromMap(m['form']),
        serviceKey: _str(m['serviceKey']).trim(),
        seo: _map(m['seo']),
        views: _int(m['views']),
        waClicks: _int(m['waClicks']),
        leads: _int(m['leads']),
        createdBy: _str(m['createdBy']),
        updatedAt: _date(m['updatedAt']),
      );
}

/// The TWO documents a campaign is, built together.
///
/// A campaign lives in two places on purpose: the public page at
/// `marketingPages/{slug}`, which an ad click fetches, and the private
/// `campaignRouting/{slug}`, which names the suppliers behind a
/// promotional fare and must never be world-readable.
///
/// The service key has to appear in both — the fan-out reads it from
/// the routing document, and the landing page needs it to choose the
/// visitor's form. Two copies of one decision is the drift this
/// codebase keeps paying for, so there is exactly ONE function that
/// produces the pair, and it takes the key from the routing document.
/// The page's own [MarketingPage.serviceKey] is ignored here: the
/// routing is the authority.
///
/// Callers must write both maps in a single batch. A campaign that
/// went live showing a hotel form while its requests still routed as
/// flights would be the failure this shape exists to prevent.
({Map<String, dynamic> page, Map<String, dynamic> routing})
    campaignDocuments({
  required MarketingPage page,
  required CampaignRouting routing,
}) {
  final p = page.toMap();
  p['serviceKey'] = routing.serviceKey;
  final r = routing.toMap();
  // Symmetric to the line above, and for the same reason: the fan-out
  // reads the ROUTING document and the admin types the name on the
  // PAGE. Copying it here is what stops "New lead — saudi-promo-tickets"
  // — the slug, because the name it wanted had never been written.
  r['name'] = page.internalName;
  return (page: p, routing: r);
}

/// How a campaign's requests reach suppliers — and the reason this
/// type exists at all.
///
/// A campaign is NOT a service. "Saudi Airline Promo 2026" is
/// categorised as an air-ticket campaign, but that category must never
/// imply that every air-ticket vendor should be asked to quote it: a
/// promotional fare is a specific commercial arrangement with specific
/// suppliers, and blasting it to the whole ticketing panel leaks the
/// campaign and wastes supplier goodwill. So the category and the
/// routing are deliberately separate decisions, and routing starts
/// UNCONFIGURED. Until an admin chooses, campaign requests are stored
/// and shown on the desk but sent to nobody — the safe failure.
enum CampaignRoutingMode {
  /// Nothing configured. Requests are saved, never distributed.
  none('none', 'No vendor routing'),

  /// Reuse the normal service panel — an explicit opt-in, never a
  /// default. This is the ONLY mode that touches service vendors.
  serviceVendors('serviceVendors', 'Existing service vendors'),

  /// Only the vendors ticked for this campaign, delivered into the
  /// campaign's own spreadsheet.
  campaignVendors('campaignVendors', 'Campaign-specific vendors'),

  /// Only the vendors ticked for this campaign, delivered into each
  /// vendor's normal sheet.
  manualVendors('manualVendors', 'Manual vendor selection');

  const CampaignRoutingMode(this.id, this.label);
  final String id;
  final String label;

  static CampaignRoutingMode fromId(String? id) =>
      CampaignRoutingMode.values.firstWhere((m) => m.id == id,
          orElse: () => CampaignRoutingMode.none);

  /// Whether this mode consults the explicit [CampaignRouting.vendorIds]
  /// list rather than the service panel.
  bool get usesExplicitVendors =>
      this == CampaignRoutingMode.campaignVendors ||
      this == CampaignRoutingMode.manualVendors;
}

/// The campaign's procurement identity: what it is, who quotes it,
/// where the rows land, and which channels are armed.
class CampaignRouting {
  const CampaignRouting({
    this.serviceKey = 'flight',
    this.name = '',
    this.leadDept = '',
    this.assignTo = const [],
    this.notifyOnLead = true,
    this.mode = CampaignRoutingMode.none,
    this.vendorIds = const [],
    this.sheetId = '',
    this.sheetUrl = '',
    this.sheetTab = '',
    this.maxVendors = 0,
    this.slaHours = 0,
    this.sheetEnabled = true,
    this.waEnabled = true,
    this.marginPct = 0,
    this.lastSyncAt = '',
  });

  /// hotel | flight | transport | umrah | hajj | visa | tour |
  /// groupTicket | other. Drives the sheet columns and the vendor-facing
  /// wording — NOT the vendor selection.
  final String serviceKey;

  // ── WHERE THE LEAD GOES, as opposed to where the QUOTE REQUEST goes ──
  //
  // Everything else on this type is about SUPPLIERS. These three are
  // about our own people, and they are a separate decision: a Saudia
  // promo is quoted by ticketing vendors but its leads might be worked
  // by the Umrah desk, because that is who converts them.
  //
  // Applied SERVER-SIDE, in the fan-out, and nowhere else. The public
  // form derives a department from the service and writes it; the
  // fan-out corrects it if this campaign says otherwise. One authority,
  // in the one place that can already read this document — and staff
  // email addresses never go anywhere near a public page.

  /// The campaign's display name, mirrored here from the page's
  /// `internalName` so the SERVER can read it.
  ///
  /// The fan-out only ever loads this document — the page is a separate
  /// doc it has no reason to fetch — and it already reads `r.name`. The
  /// write side was never built, so the name was always empty and the
  /// notification title fell back to the slug: staff were told "New lead
  /// — saudi-promo-tickets". A slug is an address, not a name.
  ///
  /// Stamped by [campaignDocuments] from the page rather than typed
  /// again here, so the two cannot drift apart.
  final String name;

  /// A [Department] id, or empty to keep the department the service
  /// implies. Overriding is the exception, so the default is "don't".
  final String leadDept;

  /// Staff emails this campaign's leads are assigned to, in order. The
  /// first one becomes `assignedTo`; all of them are notified.
  final List<String> assignTo;

  /// Whether a new lead from this campaign raises an in-app
  /// notification. On by default: a campaign nobody is watching is how
  /// a paid click goes unanswered until the next morning.
  final bool notifyOnLead;

  final CampaignRoutingMode mode;

  /// Vendor document ids, in the order the admin ticked them. Consulted
  /// only when [CampaignRoutingMode.usesExplicitVendors].
  final List<String> vendorIds;

  /// The campaign's own spreadsheet (campaignVendors mode). Empty means
  /// rows go to each vendor's normal sheet.
  ///
  /// A book holds ONE row per request — the Gateway's appendRequest is
  /// idempotent on Request ID — so it can carry ONE vendor. With more
  /// than one in [vendorIds] the fan-out sends each row to its own
  /// vendor's sheet and records why (`fanout.campaignBook`), and the
  /// panel says so before the routing is saved.
  final String sheetId;
  final String sheetUrl;
  final String sheetTab;

  /// 0 = fall back to the global cap / the service SLA.
  final int maxVendors;
  final int slaHours;

  final bool sheetEnabled;
  final bool waEnabled;
  final double marginPct;
  final String lastSyncAt;

  /// True once requests from this campaign can actually reach a
  /// supplier. Drives the admin's "not configured" warning.
  bool get isConfigured =>
      mode != CampaignRoutingMode.none &&
      (!mode.usesExplicitVendors || vendorIds.isNotEmpty);

  Map<String, dynamic> toMap() => {
        'serviceKey': serviceKey,
        'name': name,
        'leadDept': leadDept,
        'assignTo': assignTo,
        'notifyOnLead': notifyOnLead,
        'mode': mode.id,
        'vendorIds': vendorIds,
        'sheetId': sheetId,
        'sheetUrl': sheetUrl,
        'sheetTab': sheetTab,
        'maxVendors': maxVendors,
        'slaHours': slaHours,
        'sheetEnabled': sheetEnabled,
        'waEnabled': waEnabled,
        'marginPct': marginPct,
        'lastSyncAt': lastSyncAt,
      };

  factory CampaignRouting.fromMap(Map<String, dynamic> m) => CampaignRouting(
        serviceKey: _str(m['serviceKey'], 'flight'),
        name: _str(m['name']).trim(),
        leadDept: _str(m['leadDept']).trim(),
        assignTo: [
          for (final v in _list(m['assignTo'])) '$v'.trim().toLowerCase()
          ,
        ]..removeWhere((e) => e.isEmpty),
        notifyOnLead: m['notifyOnLead'] != false,
        mode: CampaignRoutingMode.fromId(m['mode']?.toString()),
        vendorIds: [
          for (final v in _list(m['vendorIds'])) v.toString()
        ],
        sheetId: _str(m['sheetId']),
        sheetUrl: _str(m['sheetUrl']),
        sheetTab: _str(m['sheetTab']),
        maxVendors: _int(m['maxVendors']),
        slaHours: _int(m['slaHours']),
        sheetEnabled: m['sheetEnabled'] != false,
        waEnabled: m['waEnabled'] != false,
        marginPct: _double(m['marginPct']),
        lastSyncAt: _iso(m['lastSyncAt']),
      );

  CampaignRouting copyWith({
    String? serviceKey,
    String? name,
    String? leadDept,
    List<String>? assignTo,
    bool? notifyOnLead,
    CampaignRoutingMode? mode,
    List<String>? vendorIds,
    String? sheetId,
    String? sheetUrl,
    String? sheetTab,
    int? maxVendors,
    int? slaHours,
    bool? sheetEnabled,
    bool? waEnabled,
    double? marginPct,
    String? lastSyncAt,
  }) =>
      CampaignRouting(
        serviceKey: serviceKey ?? this.serviceKey,
        name: name ?? this.name,
        leadDept: leadDept ?? this.leadDept,
        assignTo: assignTo ?? this.assignTo,
        notifyOnLead: notifyOnLead ?? this.notifyOnLead,
        mode: mode ?? this.mode,
        vendorIds: vendorIds ?? this.vendorIds,
        sheetId: sheetId ?? this.sheetId,
        sheetUrl: sheetUrl ?? this.sheetUrl,
        sheetTab: sheetTab ?? this.sheetTab,
        maxVendors: maxVendors ?? this.maxVendors,
        slaHours: slaHours ?? this.slaHours,
        sheetEnabled: sheetEnabled ?? this.sheetEnabled,
        waEnabled: waEnabled ?? this.waEnabled,
        marginPct: marginPct ?? this.marginPct,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      );
}

/// The campaign service categories an admin can pick. `other` exists so
/// a campaign can be run with no service semantics at all.
const kCampaignServices = <(String, String)>[
  ('flight', 'Air ticket'),
  ('hotel', 'Hotel'),
  ('transport', 'Transport'),
  ('visa', 'Visa'),
  ('umrah', 'Umrah'),
  ('hajj', 'Hajj'),
  ('tour', 'Tours'),
  ('groupTicket', 'Group tickets'),
  ('other', 'Other / independent'),
];

/// One B2B volume-incentive tier: "book [tickets]+ and get [benefit]".
class CampaignTier {
  const CampaignTier({this.tickets = 0, this.benefit = ''});
  final int tickets;
  final String benefit;

  Map<String, dynamic> toMap() => {'tickets': tickets, 'benefit': benefit};

  factory CampaignTier.fromMap(Map<dynamic, dynamic> m) => CampaignTier(
        tickets: _int(m['tickets']),
        benefit: _str(m['benefit']),
      );
}

/// One campaign FAQ entry.
class CampaignFaqItem {
  const CampaignFaqItem({this.q = '', this.a = ''});
  final String q;
  final String a;

  Map<String, dynamic> toMap() => {'q': q, 'a': a};

  factory CampaignFaqItem.fromMap(Map<dynamic, dynamic> m) => CampaignFaqItem(
        q: _str(m['q']),
        a: _str(m['a']),
      );
}

/// Structured content for the premium campaign sections. Every field is
/// optional with a safe default: an empty field simply hides its
/// section, so a half-filled campaign never breaks the public page.
class CampaignConfig {
  const CampaignConfig({
    this.heroTitle = '',
    this.heroSubtitle = '',
    this.badgeLine = '',
    this.bookingWindowText = '',
    this.countdownAtIso = '',
    this.bookingEndsAtIso = '',
    this.fareFrom = '',
    this.fareTo = '',
    this.fareCurrency = '',
    this.fareLabel = '',
    this.fareNote = '',
    this.fareDisclaimer = '',
    this.b2bTiers = const [],
    this.advancePaymentTerms = '',
    this.passportNote = '',
    this.faq = const [],
    this.ctaPrimary = '',
    this.ctaSecondary = '',
    this.termsLines = const [],
    this.showTicketForm = true,
    this.showPassport = true,
    this.showWhatsApp = true,
    this.passportTitle = '',
    this.passportBullets = const [],
    this.passportCta = '',
    this.b2bTitle = '',
    this.b2bIntro = '',
    this.b2bFootnote = '',
    this.fareTitle = '',
    this.advanceTitle = '',
    this.howTitle = '',
    this.howSteps = const [],
    this.faqTitle = '',
    this.formSubtitle = '',
    this.countdownLabel = '',
    this.countdownOpenLabel = '',
    this.countdownTitle = '',
    this.countdownBody = '',
    this.footerContactLine = '',
    this.endedTitle = '',
    this.endedBody = '',
  });

  final String heroTitle;
  final String heroSubtitle;

  /// Small campaign badge above the hero title.
  final String badgeLine;

  /// Free TEXT set by the admin (e.g. "Booking opens 18th - after
  /// 12:00 PM"). Never computed and never invented by code.
  final String bookingWindowText;

  /// ISO datetime the hero countdown ticks toward. Empty = no
  /// countdown. Once the moment passes, the countdown flips to a
  /// "booking is open" chip on its own — no code change on launch day.
  final String countdownAtIso;

  /// ISO datetime the booking window CLOSES. Drives the automatic
  /// campaign states: live -> ending soon (<24h left, counts down to
  /// close) -> closed. Empty = the window never auto-closes.
  final String bookingEndsAtIso;

  /// Structured promotional fare range for the fare showcase —
  /// admin-set numbers as TEXT ("115,000"), never computed. Empty
  /// hides the showcase (the free-text fareNote strip still works).
  final String fareFrom;
  final String fareTo;
  final String fareCurrency;
  final String fareLabel;

  /// Indicative fare text, admin-set, always presented as indicative.
  final String fareNote;
  final String fareDisclaimer;

  final List<CampaignTier> b2bTiers;

  /// Rendered verbatim; empty hides the section entirely so the site
  /// never states financial terms the admin did not write.
  final String advancePaymentTerms;
  final String passportNote;
  final List<CampaignFaqItem> faq;
  final String ctaPrimary;
  final String ctaSecondary;
  final List<String> termsLines;

  /// Section visibility switches — the admin turns a whole block off
  /// without losing its content (§ form/passport/WhatsApp toggles).
  final bool showTicketForm;
  final bool showPassport;
  final bool showWhatsApp;

  /// Per-section copy overrides — EVERY line of the public page is
  /// admin text. Empty keeps the built-in default, so a half-edited
  /// campaign never renders a blank heading.
  final String passportTitle;
  final List<String> passportBullets;
  final String passportCta;
  final String b2bTitle;
  final String b2bIntro;
  final String b2bFootnote;
  final String fareTitle;
  final String advanceTitle;
  final String howTitle;

  /// One step per entry, 'Title || Description'.
  final List<String> howSteps;
  final String faqTitle;
  final String formSubtitle;
  final String countdownLabel;
  final String countdownOpenLabel;

  /// The dedicated countdown section's heading + supporting line —
  /// a section campaign_screen.dart has since deleted (the countdown
  /// rides in the hero). Carried so old documents round-trip, READ BY
  /// NOTHING, and the editor no longer offers the fields.
  final String countdownTitle;
  final String countdownBody;
  final String footerContactLine;
  final String endedTitle;
  final String endedBody;

  Map<String, dynamic> toMap() => {
        'heroTitle': heroTitle,
        'heroSubtitle': heroSubtitle,
        'badgeLine': badgeLine,
        'bookingWindowText': bookingWindowText,
        'countdownAtIso': countdownAtIso,
        'bookingEndsAtIso': bookingEndsAtIso,
        'fareFrom': fareFrom,
        'fareTo': fareTo,
        'fareCurrency': fareCurrency,
        'fareLabel': fareLabel,
        'fareNote': fareNote,
        'fareDisclaimer': fareDisclaimer,
        'b2bTiers': [for (final t in b2bTiers) t.toMap()],
        'advancePaymentTerms': advancePaymentTerms,
        'passportNote': passportNote,
        'faq': [for (final f in faq) f.toMap()],
        'ctaPrimary': ctaPrimary,
        'ctaSecondary': ctaSecondary,
        'termsLines': termsLines,
        'showTicketForm': showTicketForm,
        'showPassport': showPassport,
        'showWhatsApp': showWhatsApp,
        'passportTitle': passportTitle,
        'passportBullets': passportBullets,
        'passportCta': passportCta,
        'b2bTitle': b2bTitle,
        'b2bIntro': b2bIntro,
        'b2bFootnote': b2bFootnote,
        'fareTitle': fareTitle,
        'advanceTitle': advanceTitle,
        'howTitle': howTitle,
        'howSteps': howSteps,
        'faqTitle': faqTitle,
        'formSubtitle': formSubtitle,
        'countdownLabel': countdownLabel,
        'countdownOpenLabel': countdownOpenLabel,
        'countdownTitle': countdownTitle,
        'countdownBody': countdownBody,
        'footerContactLine': footerContactLine,
        'endedTitle': endedTitle,
        'endedBody': endedBody,
      };

  factory CampaignConfig.fromMap(Map<String, dynamic> m) => CampaignConfig(
        heroTitle: _str(m['heroTitle']),
        heroSubtitle: _str(m['heroSubtitle']),
        badgeLine: _str(m['badgeLine']),
        bookingWindowText: _str(m['bookingWindowText']),
        countdownAtIso: _iso(m['countdownAtIso']),
        bookingEndsAtIso: _iso(m['bookingEndsAtIso']),
        fareFrom: _str(m['fareFrom']),
        fareTo: _str(m['fareTo']),
        fareCurrency: _str(m['fareCurrency']),
        fareLabel: _str(m['fareLabel']),
        fareNote: _str(m['fareNote']),
        fareDisclaimer: _str(m['fareDisclaimer']),
        b2bTiers: [
          for (final t in _list(m['b2bTiers']))
            if (t is Map) CampaignTier.fromMap(t),
        ],
        advancePaymentTerms: _str(m['advancePaymentTerms']),
        passportNote: _str(m['passportNote']),
        faq: [
          for (final f in _list(m['faq']))
            if (f is Map) CampaignFaqItem.fromMap(f),
        ],
        ctaPrimary: _str(m['ctaPrimary']),
        ctaSecondary: _str(m['ctaSecondary']),
        termsLines: [
          for (final l in _list(m['termsLines'])) '$l',
        ],
        showTicketForm: m['showTicketForm'] != false,
        showPassport: m['showPassport'] != false,
        showWhatsApp: m['showWhatsApp'] != false,
        passportTitle: _str(m['passportTitle']),
        passportBullets: [
          for (final l in _list(m['passportBullets'])) '$l',
        ],
        passportCta: _str(m['passportCta']),
        b2bTitle: _str(m['b2bTitle']),
        b2bIntro: _str(m['b2bIntro']),
        b2bFootnote: _str(m['b2bFootnote']),
        fareTitle: _str(m['fareTitle']),
        advanceTitle: _str(m['advanceTitle']),
        howTitle: _str(m['howTitle']),
        howSteps: [
          for (final l in _list(m['howSteps'])) '$l',
        ],
        faqTitle: _str(m['faqTitle']),
        formSubtitle: _str(m['formSubtitle']),
        countdownLabel: _str(m['countdownLabel']),
        countdownOpenLabel: _str(m['countdownOpenLabel']),
        countdownTitle: _str(m['countdownTitle']),
        countdownBody: _str(m['countdownBody']),
        footerContactLine: _str(m['footerContactLine']),
        endedTitle: _str(m['endedTitle']),
        endedBody: _str(m['endedBody']),
      );

  // ── Derived copy ──────────────────────────────────────────────────
  //
  // Two facts on this page were stored twice: the booking window (as ISO
  // dates AND as free text) and the promotional fare (as a from/to pair
  // AND as a note). Stored twice means free to disagree, and both did.
  //
  // The booking-window card fell back to the literal string "To be
  // announced — submit your request early" when its free-text field was
  // empty — while the two ISO fields two rows above it in the same
  // editor held 18 and 31 August. Every visitor to a paid-ads landing
  // page was told the dates were unknown by a page that knew them.
  //
  // The rule everywhere below: explicit text is an OVERRIDE, the
  // structured data is the source, and when there is neither the
  // section hides. A campaign page must never invent content.

  /// Pakistan Standard Time. A fixed offset — PKT has no daylight
  /// saving — so this needs no timezone database.
  static const Duration _pkt = Duration(hours: 5);

  /// The last 48 hours before closing read as "closing soon".
  static const Duration closingSoon = Duration(hours: 48);

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static DateTime? _parseUtc(String iso) {
    final s = iso.trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s)?.toUtc();
  }

  /// `18 Aug 2026, 12:00 PM PKT` — the customer's own clock, named, so
  /// nobody has to work out which midnight is meant.
  static String formatPkt(DateTime utc) {
    final t = utc.add(_pkt);
    final h24 = t.hour;
    final h = h24 % 12 == 0 ? 12 : h24 % 12;
    final mm = t.minute.toString().padLeft(2, '0');
    return '${t.day} ${_months[t.month - 1]} ${t.year}, '
        '$h:$mm ${h24 < 12 ? 'AM' : 'PM'} PKT';
  }

  /// What the BOOKING WINDOW card says.
  ///
  /// Precedence: [bookingWindowText] → derived from the ISO pair → ''
  /// (which hides the card). Never a placeholder: "to be announced" is
  /// a claim, and it is false whenever a date is on file.
  String bookingWindowLine({DateTime? now}) {
    final override = bookingWindowText.trim();
    if (override.isNotEmpty) return override;

    final opens = _parseUtc(countdownAtIso);
    final closes = _parseUtc(bookingEndsAtIso);
    if (opens == null && closes == null) return '';

    final at = (now ?? DateTime.now()).toUtc();
    if (opens != null && at.isBefore(opens)) {
      return 'Booking opens ${formatPkt(opens)}';
    }
    // Open, or opened. What matters now is the closing edge.
    if (closes == null) return 'Booking open now';
    if (!at.isBefore(closes)) return 'Booking closed';
    final left = closes.difference(at);
    return left <= closingSoon
        ? 'Closing soon — until ${formatPkt(closes)}'
        : 'Booking open until ${formatPkt(closes)}';
  }

  /// `PKR 115,000–140,000`, from the structured pair. Empty when the
  /// pair is not set.
  String get fareRangeText {
    final from = fareFrom.trim();
    final to = fareTo.trim();
    if (from.isEmpty && to.isEmpty) return '';
    // Currency defaults to PKR rather than rendering a bare number:
    // an unlabelled price on a Pakistani travel page is ambiguous in
    // exactly the direction that costs money.
    final cur = fareCurrency.trim().isEmpty ? 'PKR' : fareCurrency.trim();
    if (to.isEmpty) return '$cur $from';
    if (from.isEmpty) return '$cur $to';
    return '$cur $from–$to';
  }

  /// What the INDICATIVE FARES card says.
  ///
  /// Precedence: [fareNote] → derived from the from/to pair → '' — with
  /// ONE exception that is the whole point of this method.
  ///
  /// The note was carrying `135,000–145,000` while the pair said
  /// `115,000–140,000`. Making the note a plain override would have let
  /// that stale string WIN and put a bottom-of-range fare PKR 20,000 too
  /// high in front of every visitor to a paid-ads page — fixing the
  /// architecture by shipping the bug it was meant to prevent.
  ///
  /// So an override that quotes a DIFFERENT price than the structured
  /// pair is not honoured; the derived line is used instead and the
  /// editor shows an amber hint naming the mismatch. Custom copy that
  /// agrees with the numbers, or carries no numbers at all, is honoured
  /// exactly as written. The admin keeps their override; they simply
  /// cannot use it to state a second price.
  String indicativeFareLine() {
    final override = fareNote.trim();
    final range = fareRangeText;
    if (override.isNotEmpty &&
        !(range.isNotEmpty && textContradictsFare(override))) {
      return override;
    }
    if (range.isEmpty) return '';
    final label = fareLabel.trim().isEmpty
        ? 'Promotional fares'
        : fareLabel.trim();
    return '$label from $range*';
  }

  /// Money-shaped numbers found in [text], normalised — used to tell
  /// whether a free-text override contradicts the structured pair.
  ///
  /// "Money-shaped" means comma-grouped (`115,000`) or five digits and
  /// up (`115000`). A bare four-digit number is far more often a YEAR —
  /// "Saudi Promo 2026" — and flagging that would teach the admin to
  /// dismiss the warning, which is exactly how a real mismatch gets
  /// through.
  static List<String> numbersIn(String text) =>
      RegExp(r'\d{1,3}(?:,\d{3})+|\d{5,}')
          .allMatches(text)
          .map((m) => m.group(0)!.replaceAll(',', ''))
          .toList();

  /// True when a free-text field quotes a fare that the structured pair
  /// does not. Drives the editor's amber hint — a warning, never a
  /// blocked save, because the admin may legitimately be mid-edit.
  bool textContradictsFare(String text) {
    final found = numbersIn(text);
    if (found.isEmpty) return false;
    final expected = {
      ...numbersIn(fareFrom),
      ...numbersIn(fareTo),
    };
    if (expected.isEmpty) return false;
    // Any figure in the prose that is not one of the two saved numbers
    // is a second price on the page.
    return found.any((n) => !expected.contains(n));
  }
}

/// Default campaign block for the Saudi Airlines Promo 2026 page — the
/// renderer's fallback until the admin saves its own campaign content.
/// Same contract as [saudiPromoSeed]: the moment a document carries a
/// `campaign` map, that map wins and this constant is never consulted.
///
/// Deliberately unset here: bookingWindowText (dates are announced by
/// the airline — the admin types the real text) and advancePaymentTerms
/// (financial terms are only ever stated by the admin, verbatim).
const CampaignConfig saudiCampaignSeed = CampaignConfig(
  heroTitle: 'Saudi Airlines Promo 2026',
  heroSubtitle:
      'A MavensFly campaign for Saudi Airlines promotional fares — '
      'Lahore to Jeddah and Madinah for Umrah season. Submit your '
      'request now so your booking is prepared before the window opens.',
  badgeLine: 'MavensFly Campaign · Saudi Airlines Promotional Fares',
  // The structured pair drives the fare showcase; the note is the
  // small print beside it. Both carry the SAME figures — an earlier
  // seed shipped 135,000–145,000, which was simply the wrong price to
  // put in front of a customer.
  fareFrom: '115,000',
  fareTo: '140,000',
  fareCurrency: 'PKR',
  fareLabel: 'Promotional fares',
  fareNote: 'Promotional fares from PKR 115,000–140,000*',
  fareDisclaimer:
      '*Indicative range only, released by the airline and subject to '
      'availability, date and fare class. Your final fare is the one we '
      'confirm in writing through the quotation process — nothing is '
      'payable before that written confirmation.',
  b2bTiers: [
    CampaignTier(tickets: 20, benefit: '1 Umrah visa free'),
    CampaignTier(tickets: 30, benefit: '2 Umrah visas free'),
  ],
  passportNote:
      'Send your passport details before the booking window opens and '
      'our team prepares your file in advance — names, documents and '
      'segments ready, so your request is first in line the moment '
      'booking starts.',
  ctaPrimary: 'Reserve My Seats',
  ctaSecondary: 'See Campaign Details',
);

/// The content vocabulary a campaign page understands.
///
/// EVERY KEY HERE IS READ BY THE RENDERER — that is the rule, and
/// campaign_content_keys_test.dart enforces it in both directions.
///
/// Eleven keys used to be in this list that the page had stopped
/// rendering: fareCardTitle, fareBand, urgencyLine, deadline,
/// primaryCtaLabel, secondaryCtaLabel, whyTitle, finalCtaLine,
/// originalPrice, promoPrice, discountLabel — plus the "why-us
/// bullets" box. They were superseded by the structured
/// [CampaignConfig] block (fareFrom/fareTo, ctaPrimary/ctaSecondary,
/// its own FAQ list) and nobody removed the old inputs. An operator
/// could type a promo price into a box and publish, and the page would
/// not change; the only feedback was the page itself, which said
/// nothing.
///
/// Their stored VALUES are untouched — the editor merges over the
/// existing draft, so nothing anyone typed is thrown away. They are
/// simply no longer offered.
const List<(String, String)> contentKeys = [
  ('heading', 'Main heading (H1)'),
  ('subheading', 'Subheading'),
  ('badge', 'Header badge chip'),
  ('heroImageUrl',
      'Airline artwork/logo URL (hero right side, desktop)'),
  ('airlineName', 'Airline wordmark in the hero (default SAUDIA)'),
  ('fareNote', 'Fare small print'),
  ('whatsapp', 'WhatsApp number (digits, intl format)'),
  ('whatsappPrefill', 'WhatsApp pre-filled message'),
  ('formTitle', 'Form headline'),
  ('terms', 'Terms & conditions (short)'),
];

/// The first campaign, seeded from the researched landing spec
/// (docs/specs/saudia-landing-spec.md). This is the DEFAULT the admin
/// edits over — the moment a marketingPages/saudi-promo-tickets doc is
/// published, the doc wins and this map is never consulted again.
final Map<String, dynamic> saudiPromoSeed = {
  'heading': 'Saudia Se Jeddah & Madinah — Direct From Lahore',
  'subheading':
      'Promo fares for Umrah season 2026, confirmed on WhatsApp in '
          'minutes. Sahi fare, seedha jawab — no hidden charges, and no '
          'payment until your ticket is confirmed in writing.',
  'badge': 'Saudia Ticketing Specialists — Lahore',
  'fareCardTitle': 'Lahore – Jeddah — Return, Economy',
  'fareBand': 'This week\'s promo band: ask on WhatsApp',
  'fareNote':
      'Fares are released weekly by the airline. Your exact fare is '
          'confirmed on WhatsApp before any payment — what we quote is '
          'what you pay.',
  'urgencyLine':
      'Fare bands change weekly — this week\'s release can sell out '
          'before Friday.',
  'primaryCtaLabel': 'Get This Week\'s Fare on WhatsApp',
  'secondaryCtaLabel': 'Request Exact Quote',
  'whatsapp': '923257359610',
  'whatsappPrefill': 'AoA, Saudia Promo — mujhe Lahore-Jeddah return fare '
      'chahiye. Dates: ',
  'whyTitle': 'Why pilgrims fly Saudia with MavensFly',
  'formTitle':
      'Get your confirmed Saudia fare — reply within office hours, '
          'usually under 1 hour.',
  'finalCtaLine': 'Lock your dates before this week\'s band closes.',
  'terms': 'Fares subject to availability and date. Final fare confirmed '
      'in writing before booking. No advance payment required.',
  'whyBullets': [
    'Generous checked baggage on Saudia Umrah fares — we state your '
        'exact fare class and allowance with the quote',
    'Up to 5L Zamzam allowance on the Saudi return',
    'Direct Lahore to Jeddah and Madinah',
    'Halal meals and prayer announcements onboard',
    'Fly into Jeddah, return from Madinah — open-jaw on request',
  ],
  'faqs': [
    {
      'q': 'How much baggage do I get on Saudia for Umrah?',
      'a': 'It depends on the fare class — we always state which class '
          'your quote is and its exact allowance, so there are no airport '
          'surprises. Up to 5L of Zamzam is allowed separately on Saudi '
          'return flights.',
    },
    {
      'q': 'Is the fare you quote final? Koi hidden charges to nahin?',
      'a': 'The WhatsApp quote is the total in PKR including taxes, valid '
          'for the period we state. You pay nothing until the fare is '
          'confirmed in writing.',
    },
    {
      'q': 'How and when do I pay?',
      'a': 'After written confirmation: bank transfer, online card '
          'payment, or cash at our Lahore office. Your ticket is issued '
          'and sent on WhatsApp after payment.',
    },
    {
      'q': 'Can you change my dates after booking?',
      'a': 'Yes — Saudia date changes carry an airline fee that depends '
          'on fare class; we state the change and refund policy with your '
          'quote before you pay.',
    },
    {
      'q': 'Do you also arrange the Umrah visa and hotels?',
      'a': 'Yes — ticket only, or the full package with visa, Makkah and '
          'Madinah hotels and transport. Tell us on WhatsApp and we quote '
          'both, no obligation.',
    },
  ],
  'trust': [
    'Registered Lahore travel agency — visit us any working day',
    'Pay by bank transfer, online card payment or cash',
    'No advance payment — pay only after written fare confirmation',
  ],
};
