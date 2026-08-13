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

  /// title, description, canonical, ogTitle, ogDescription, ogImage,
  /// noindex (bool), keywords.
  final Map<String, dynamic> seo;

  final int views;
  final int waClicks;
  final int leads;
  final String createdBy;
  final DateTime? updatedAt;

  /// Whether the public page should render right now: published, and
  /// inside the campaign window when one is set. (The same check runs
  /// on the client renderer; scheduling flips are also enforced by the
  /// hourly server cron so a page expires even with nobody watching.)
  bool get liveNow {
    if (status != 'published') return false;
    final now = DateTime.now();
    if (startAt != null && now.isBefore(startAt!)) return false;
    if (endAt != null && now.isAfter(endAt!)) return false;
    return true;
  }

  double get conversionRate => views == 0 ? 0 : leads / views;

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
        slug: m['slug'] as String? ?? id,
        internalName: m['internalName'] as String? ?? '',
        status: m['status'] as String? ?? 'draft',
        startAt: DateTime.tryParse(m['startAt'] as String? ?? ''),
        endAt: DateTime.tryParse(m['endAt'] as String? ?? ''),
        draft: Map<String, dynamic>.from(m['draft'] as Map? ?? const {}),
        published:
            Map<String, dynamic>.from(m['published'] as Map? ?? const {}),
        campaign: m['campaign'] is Map
            ? CampaignConfig.fromMap(
                Map<String, dynamic>.from(m['campaign'] as Map))
            : null,
        seo: Map<String, dynamic>.from(m['seo'] as Map? ?? const {}),
        views: (m['views'] as num?)?.toInt() ?? 0,
        waClicks: (m['waClicks'] as num?)?.toInt() ?? 0,
        leads: (m['leads'] as num?)?.toInt() ?? 0,
        createdBy: m['createdBy'] as String? ?? '',
        updatedAt: DateTime.tryParse(m['updatedAt'] as String? ?? ''),
      );
}

/// One B2B volume-incentive tier: "book [tickets]+ and get [benefit]".
class CampaignTier {
  const CampaignTier({this.tickets = 0, this.benefit = ''});
  final int tickets;
  final String benefit;

  Map<String, dynamic> toMap() => {'tickets': tickets, 'benefit': benefit};

  factory CampaignTier.fromMap(Map<dynamic, dynamic> m) => CampaignTier(
        tickets: (m['tickets'] as num?)?.toInt() ?? 0,
        benefit: m['benefit'] as String? ?? '',
      );
}

/// One campaign FAQ entry.
class CampaignFaqItem {
  const CampaignFaqItem({this.q = '', this.a = ''});
  final String q;
  final String a;

  Map<String, dynamic> toMap() => {'q': q, 'a': a};

  factory CampaignFaqItem.fromMap(Map<dynamic, dynamic> m) => CampaignFaqItem(
        q: m['q'] as String? ?? '',
        a: m['a'] as String? ?? '',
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

  /// The dedicated countdown section's heading + supporting line.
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
        heroTitle: m['heroTitle'] as String? ?? '',
        heroSubtitle: m['heroSubtitle'] as String? ?? '',
        badgeLine: m['badgeLine'] as String? ?? '',
        bookingWindowText: m['bookingWindowText'] as String? ?? '',
        countdownAtIso: m['countdownAtIso'] as String? ?? '',
        bookingEndsAtIso: m['bookingEndsAtIso'] as String? ?? '',
        fareFrom: m['fareFrom'] as String? ?? '',
        fareTo: m['fareTo'] as String? ?? '',
        fareCurrency: m['fareCurrency'] as String? ?? '',
        fareLabel: m['fareLabel'] as String? ?? '',
        fareNote: m['fareNote'] as String? ?? '',
        fareDisclaimer: m['fareDisclaimer'] as String? ?? '',
        b2bTiers: [
          for (final t in m['b2bTiers'] as List? ?? const [])
            if (t is Map) CampaignTier.fromMap(t),
        ],
        advancePaymentTerms: m['advancePaymentTerms'] as String? ?? '',
        passportNote: m['passportNote'] as String? ?? '',
        faq: [
          for (final f in m['faq'] as List? ?? const [])
            if (f is Map) CampaignFaqItem.fromMap(f),
        ],
        ctaPrimary: m['ctaPrimary'] as String? ?? '',
        ctaSecondary: m['ctaSecondary'] as String? ?? '',
        termsLines: [
          for (final l in m['termsLines'] as List? ?? const []) '$l',
        ],
        showTicketForm: m['showTicketForm'] != false,
        showPassport: m['showPassport'] != false,
        showWhatsApp: m['showWhatsApp'] != false,
        passportTitle: m['passportTitle'] as String? ?? '',
        passportBullets: [
          for (final l in m['passportBullets'] as List? ?? const []) '$l',
        ],
        passportCta: m['passportCta'] as String? ?? '',
        b2bTitle: m['b2bTitle'] as String? ?? '',
        b2bIntro: m['b2bIntro'] as String? ?? '',
        b2bFootnote: m['b2bFootnote'] as String? ?? '',
        fareTitle: m['fareTitle'] as String? ?? '',
        advanceTitle: m['advanceTitle'] as String? ?? '',
        howTitle: m['howTitle'] as String? ?? '',
        howSteps: [
          for (final l in m['howSteps'] as List? ?? const []) '$l',
        ],
        faqTitle: m['faqTitle'] as String? ?? '',
        formSubtitle: m['formSubtitle'] as String? ?? '',
        countdownLabel: m['countdownLabel'] as String? ?? '',
        countdownOpenLabel: m['countdownOpenLabel'] as String? ?? '',
        countdownTitle: m['countdownTitle'] as String? ?? '',
        countdownBody: m['countdownBody'] as String? ?? '',
        footerContactLine: m['footerContactLine'] as String? ?? '',
        endedTitle: m['endedTitle'] as String? ?? '',
        endedBody: m['endedBody'] as String? ?? '',
      );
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
  fareNote: 'Promotional fares from PKR 135,000–145,000*',
  fareDisclaimer:
      '*Indicative range only, released by the airline and subject to '
      'availability, date and fare class. Your final fare is the one we '
      'confirm in writing through the quotation process — nothing is '
      'payable before that written confirmation.',
  b2bTiers: [
    CampaignTier(tickets: 10, benefit: '1 Umrah visa free'),
    CampaignTier(tickets: 20, benefit: '1 infant ticket free'),
    CampaignTier(tickets: 30, benefit: 'Infant + child ticket free'),
  ],
  passportNote:
      'Send your passport details before the booking window opens and '
      'our team prepares your file in advance — names, documents and '
      'segments ready, so your request is first in line the moment '
      'booking starts.',
  ctaPrimary: 'Reserve My Seats',
  ctaSecondary: 'See Campaign Details',
);

/// The content vocabulary a campaign page understands. Everything is a
/// string unless noted; every one is editable in the admin editor.
const List<(String, String)> contentKeys = [
  ('heading', 'Main heading (H1)'),
  ('subheading', 'Subheading'),
  ('badge', 'Header badge chip'),
  ('heroImageUrl',
      'Airline artwork/logo URL (hero right side, desktop)'),
  ('airlineName', 'Airline wordmark in the hero (default SAUDIA)'),
  ('fareCardTitle', 'Fare card title (e.g. Lahore - Jeddah, Return)'),
  ('fareBand', 'Fare band (e.g. PKR 185,000 - 230,000, taxes included)'),
  ('fareNote', 'Fare small print'),
  ('urgencyLine', 'Urgency line (hero)'),
  ('deadline', 'Urgency deadline date shown in the line'),
  ('primaryCtaLabel', 'Primary CTA label (WhatsApp)'),
  ('secondaryCtaLabel', 'Secondary CTA label (scroll to form)'),
  ('whatsapp', 'WhatsApp number (digits, intl format)'),
  ('whatsappPrefill', 'WhatsApp pre-filled message'),
  ('whyTitle', 'Why-us strip title'),
  ('formTitle', 'Form headline'),
  ('finalCtaLine', 'Final CTA line'),
  ('terms', 'Terms & conditions (short)'),
  ('originalPrice', 'Original price (display only)'),
  ('promoPrice', 'Promo price (display only)'),
  ('discountLabel', 'Discount label (e.g. Save 15%)'),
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
      'a': 'After written confirmation: JazzCash, EasyPaisa, bank '
          'transfer, or card at our Lahore office. Your ticket is issued '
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
    'Pay by JazzCash, EasyPaisa, bank transfer or card',
    'No advance payment — pay only after written fare confirmation',
  ],
};
