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
        seo: Map<String, dynamic>.from(m['seo'] as Map? ?? const {}),
        views: (m['views'] as num?)?.toInt() ?? 0,
        waClicks: (m['waClicks'] as num?)?.toInt() ?? 0,
        leads: (m['leads'] as num?)?.toInt() ?? 0,
        createdBy: m['createdBy'] as String? ?? '',
        updatedAt: DateTime.tryParse(m['updatedAt'] as String? ?? ''),
      );
}

/// The content vocabulary a campaign page understands. Everything is a
/// string unless noted; every one is editable in the admin editor.
const List<(String, String)> contentKeys = [
  ('heading', 'Main heading (H1)'),
  ('subheading', 'Subheading'),
  ('badge', 'Header badge chip'),
  ('heroImageUrl', 'Hero image URL'),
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
