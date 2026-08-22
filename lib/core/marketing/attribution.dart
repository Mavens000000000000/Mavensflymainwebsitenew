/// §17 — where a lead actually came from.
///
/// `Inquiry.source` and `Inquiry.campaign` have existed since the CRM
/// shipped. They already flow to the desk, to the leads grid and out to
/// the Google Sheet. What they have never been is TRUE: every form
/// hard-codes `source: 'website'`, and the only place that ever set a
/// campaign was the promo landing page — which concatenated the UTM
/// parameters into a WhatsApp message string and threw them away.
///
/// So the answer to "which ad produced this booking" was, and is, "ask
/// the customer". This file is the fix, and it is deliberately two
/// functions and one storage key rather than an analytics integration:
///
///   1. capture — once, at boot, from the URL the visitor landed on.
///   2. stamp   — once, in `submitInquiry`, onto every lead.
///
/// ── FIRST TOUCH, NOT LAST ──────────────────────────────────────────────
///
/// A visitor clicks a Meta ad, browses, leaves, searches the brand name
/// on Google two days later and then enquires. Last-touch attribution
/// credits Google for a lead the ad bought. First touch is what tells
/// the owner which spend is working, so the first attributed click is
/// kept and later ones do not overwrite it.
///
/// With one exception: after [_firstTouchTtl] a genuinely new campaign
/// click replaces it. Otherwise a customer who first arrived through a
/// 2026 Umrah ad would still be credited to it in 2028 — first touch is
/// a claim about one buying decision, not about a person forever.
///
/// ── NOTHING IDENTIFYING IS STORED ──────────────────────────────────────
///
/// Campaign names, click ids and a referring HOST. No path, no query
/// string beyond the known keys, no email, no phone. The referrer's path
/// can carry a search term someone typed, and that is not ours to keep.
library;

import 'dart:convert';

import 'attribution_store_stub.dart'
    if (dart.library.js_interop) 'attribution_store_web.dart';

/// The parameters worth keeping, in the order a report reads them.
///
/// `utm_id` is in there because Meta's own dynamic-parameter set uses it
/// for `{{campaign.id}}`, and the campaign ID is the key that joins a
/// lead to a row in Ads Manager. Without it the CRM could show which
/// campaign NAME a lead came from but never point at the campaign
/// itself.
const kUtmKeys = <String>[
  'utm_source', 'utm_medium', 'utm_campaign', 'utm_id',
  'utm_content', 'utm_term',
];

/// Ad-platform click ids. Their presence identifies the platform even
/// when whoever built the ad forgot the UTM tags — which is most of the
/// time.
const kClickIds = <String, String>{
  'gclid': 'google-ads',
  'gbraid': 'google-ads',
  'wbraid': 'google-ads',
  'fbclid': 'meta-ads',
  'ttclid': 'tiktok-ads',
  'msclkid': 'microsoft-ads',
  'li_fat_id': 'linkedin-ads',
};

/// The lead-source vocabulary, as data rather than as free text typed
/// into a box. A fixed set is the whole point: "fb", "FB Ads", "facebook"
/// and "Meta" are one source, and a report that treats them as four is
/// not a report.
const kLeadSources = <String>[
  'website',        // organic arrival, no attribution at all
  'google-ads',
  'meta-ads',
  'tiktok-ads',
  'microsoft-ads',
  'linkedin-ads',
  'google-organic',
  'social-organic',
  'referral',       // another site linked to us
  'email',
  'whatsapp',
  'campaign',       // one of our own /promo/ landing pages
  'manual',         // typed in by staff
  'walk-in',
];

/// utm_source values we recognise, folded onto the vocabulary above.
const _sourceAliases = <String, String>{
  'google': 'google-organic',
  'bing': 'google-organic',
  'facebook': 'social-organic',
  'fb': 'social-organic',
  'instagram': 'social-organic',
  'ig': 'social-organic',
  'tiktok': 'social-organic',
  'youtube': 'social-organic',
  'linkedin': 'social-organic',
  'whatsapp': 'whatsapp',
  'email': 'email',
  'newsletter': 'email',
};

/// Hosts that mean "organic search" rather than "a site linked to us".
const _searchHosts = <String>[
  'google.', 'bing.', 'duckduckgo.', 'yahoo.', 'ecosia.', 'brave.',
];

/// How long a first touch stands before a new campaign click replaces it.
const _firstTouchTtl = Duration(days: 30);

const _storageKey = 'mf_attribution_v1';

/// One captured arrival.
class Attribution {
  const Attribution({
    this.source = 'website',
    this.campaign = '',
    this.utm = const {},
    this.clickId = '',
    this.referrerHost = '',
    this.landingPath = '',
    this.at,
  });

  /// One of [kLeadSources].
  final String source;

  /// `utm_campaign`, or the click-id platform when no tag was set.
  final String campaign;

  /// The raw utm_* parameters, for a report that wants medium/content.
  final Map<String, String> utm;

  /// `gclid=…`, kept so a click can be matched back to the ad platform.
  final String clickId;

  /// Host only. The path can carry someone's search terms.
  final String referrerHost;

  /// The page the visitor landed on — which ad creative sent them where.
  final String landingPath;

  final DateTime? at;

  /// True when this carries no information a report could use. An
  /// organic arrival is not worth storing or stamping over.
  bool get isEmpty =>
      utm.isEmpty && clickId.isEmpty && referrerHost.isEmpty;

  Map<String, dynamic> toMap() => {
        'source': source,
        if (campaign.isNotEmpty) 'campaign': campaign,
        if (utm.isNotEmpty) 'utm': utm,
        if (clickId.isNotEmpty) 'clickId': clickId,
        if (referrerHost.isNotEmpty) 'referrerHost': referrerHost,
        if (landingPath.isNotEmpty) 'landingPath': landingPath,
        'at': (at ?? DateTime.now().toUtc()).toUtc().toIso8601String(),
      };

  static Attribution fromMap(Map<String, dynamic> m) => Attribution(
        source: m['source'] as String? ?? 'website',
        campaign: m['campaign'] as String? ?? '',
        utm: {
          for (final e in (m['utm'] as Map? ?? const {}).entries)
            '${e.key}': '${e.value}',
        },
        clickId: m['clickId'] as String? ?? '',
        referrerHost: m['referrerHost'] as String? ?? '',
        landingPath: m['landingPath'] as String? ?? '',
        at: DateTime.tryParse(m['at'] as String? ?? ''),
      );

  /// Reads one arrival out of a landing URL and a referrer.
  ///
  /// Pure, so the whole vocabulary is testable without a browser.
  static Attribution read(Uri uri, {String referrer = ''}) {
    final q = uri.queryParameters;
    final utm = <String, String>{
      for (final k in kUtmKeys)
        if ((q[k] ?? '').trim().isNotEmpty) k: q[k]!.trim(),
    };
    var clickId = '';
    var clickSource = '';
    for (final e in kClickIds.entries) {
      final v = (q[e.key] ?? '').trim();
      if (v.isNotEmpty) {
        clickId = '${e.key}=$v';
        clickSource = e.value;
        break;
      }
    }
    var referrerHost = '';
    if (referrer.isNotEmpty) {
      final r = Uri.tryParse(referrer);
      final host = (r?.host ?? '').toLowerCase();
      // Our own pages are not a referral.
      if (host.isNotEmpty && host != uri.host) referrerHost = host;
    }
    return Attribution(
      source: _sourceFor(utm, clickSource, referrerHost, uri.path),
      campaign: (utm['utm_campaign'] ?? '').isNotEmpty
          ? utm['utm_campaign']!
          : (uri.path.startsWith('/promo/')
              ? uri.pathSegments.length > 1 ? uri.pathSegments[1] : ''
              : clickSource),
      utm: utm,
      clickId: clickId,
      referrerHost: referrerHost,
      landingPath: uri.path,
      at: DateTime.now().toUtc(),
    );
  }

  /// The vocabulary decision, in the order a marketer would make it.
  ///
  /// A paid click id is the strongest signal there is — it is issued by
  /// the ad platform itself and cannot be mistyped into a form. A UTM
  /// tag is next, because a person wrote it. The referrer is last,
  /// because it is whatever the browser felt like sending.
  static String _sourceFor(Map<String, String> utm, String clickSource,
      String referrerHost, String path) {
    if (clickSource.isNotEmpty) return clickSource;
    final medium = (utm['utm_medium'] ?? '').toLowerCase();
    final src = (utm['utm_source'] ?? '').toLowerCase();
    if (src.isNotEmpty) {
      // An explicit paid medium beats the platform's organic name:
      // utm_source=facebook&utm_medium=cpc is an ad, not a page post.
      if (medium == 'cpc' || medium == 'ppc' || medium == 'paid' ||
          medium.contains('paid')) {
        if (src.contains('google')) return 'google-ads';
        if (src.contains('facebook') || src.contains('meta') ||
            src.contains('instagram')) {
          return 'meta-ads';
        }
        if (src.contains('tiktok')) return 'tiktok-ads';
      }
      final alias = _sourceAliases[src];
      if (alias != null) return alias;
      if (medium == 'email') return 'email';
      return 'referral';
    }
    if (referrerHost.isNotEmpty) {
      if (_searchHosts.any(referrerHost.contains)) return 'google-organic';
      return 'referral';
    }
    // Landing straight on one of our own campaign pages with no tags at
    // all still tells us something: whoever shared the link shared THAT
    // page.
    if (path.startsWith('/promo/')) return 'campaign';
    return 'website';
  }
}

/// Captures the arrival, first touch wins.
///
/// Safe to call on every boot; safe to call when storage is unavailable
/// (a private window, a browser blocking site data) — it simply keeps
/// the value in memory for the session instead.
Attribution captureAttribution(Uri uri, {String referrer = ''}) {
  final arriving = Attribution.read(uri, referrer: referrer);
  final stored = _stored();
  if (arriving.isEmpty) return stored ?? arriving;
  if (stored != null && !stored.isEmpty) {
    final age = DateTime.now().toUtc().difference(stored.at ?? DateTime(2000));
    // A genuinely new campaign click after the window replaces the old
    // first touch. Same campaign, or inside the window: first touch
    // stands.
    final sameCampaign = stored.campaign == arriving.campaign &&
        stored.source == arriving.source;
    if (sameCampaign || age < _firstTouchTtl) return stored;
  }
  _memory = arriving;
  try {
    writeAttributionRaw(_storageKey, json.encode(arriving.toMap()));
  } catch (_) {
    // Private window, storage disabled, quota — the session copy stands.
  }
  return arriving;
}

/// What to stamp on a lead. Never null; an unattributed visit reads as
/// the plain `website` source every form already claims.
Attribution currentAttribution() => _stored() ?? const Attribution();

Attribution? _memory;

Attribution? _stored() {
  if (_memory != null) return _memory;
  try {
    final raw = readAttributionRaw(_storageKey);
    if (raw == null || raw.isEmpty) return null;
    final decoded = json.decode(raw);
    if (decoded is! Map) return null;
    _memory = Attribution.fromMap(Map<String, dynamic>.from(decoded));
    return _memory;
  } catch (_) {
    return null;
  }
}

/// Test seam — clears the in-memory copy so a rig can re-read storage.
void resetAttributionCacheForTest() => _memory = null;
