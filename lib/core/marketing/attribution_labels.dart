/// Attribution, in words a person can act on.
///
/// ── WHY THIS IS NOT JUST `.toString()` ─────────────────────────────────
///
/// Every lead from a paid click already carries the whole picture:
/// source, medium, campaign, campaign id, ad set, ad, click id,
/// referring host and landing page. None of it was ever shown. The lead
/// dialog printed `Source: meta-ads` and stopped; the `attribution` map
/// — the half that says WHICH AD — was written on every lead and read
/// by nothing.
///
/// Showing it raw would have been worse than not showing it. A row
/// reading `utm_term: 30-45-lahore-lookalike` is a database field on a
/// screen. What the owner needs to read is `Ad set · 30-45 Lahore
/// lookalike`, because the decision they are making is which ad set to
/// keep paying for.
///
/// ── THE SAME KEY MEANS DIFFERENT THINGS ────────────────────────────────
///
/// This is the part a generic pretty-printer gets wrong. `utm_term` is
/// the AD SET on Meta and the KEYWORD on Google — the platforms simply
/// do not agree, and labelling a Google keyword "Ad set" is a wrong
/// answer stated confidently. So the labels are chosen per platform,
/// and a platform nobody recognises gets the neutral wording rather
/// than a guess.
library;

/// One row of the attribution panel.
typedef AttributionRow = ({String label, String value});

/// The lead-source slugs, in the words the owner uses.
const _sourceNames = <String, String>{
  'website': 'Website (no ad)',
  'google-ads': 'Google Ads',
  'meta-ads': 'Meta Ads',
  'tiktok-ads': 'TikTok Ads',
  'microsoft-ads': 'Microsoft Ads',
  'linkedin-ads': 'LinkedIn Ads',
  'google-organic': 'Google (organic)',
  'social-organic': 'Social (organic)',
  'referral': 'Another website',
  'email': 'Email',
  'whatsapp': 'WhatsApp',
  'campaign': 'Campaign landing page',
  'manual': 'Added by staff',
  'walk-in': 'Walk-in',
  'google-sheet': 'Google Sheet import',
};

/// `meta-ads` → `Meta Ads`. An unknown slug is title-cased rather than
/// dropped: a source this file has not met yet is still information.
String sourceLabel(String source) {
  final s = source.trim();
  if (s.isEmpty) return '';
  final known = _sourceNames[s];
  if (known != null) return known;
  return s
      .split(RegExp(r'[-_\s]+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

/// `paid_social` → `Paid social`. The medium is the one field ad
/// platforms let people type freely, so unknown values pass through
/// readably rather than being forced into a vocabulary.
String mediumLabel(String medium) {
  const known = <String, String>{
    'cpc': 'Paid click',
    'ppc': 'Paid click',
    'paid': 'Paid',
    'paid_social': 'Paid social',
    'paidsocial': 'Paid social',
    'social': 'Social',
    'organic': 'Organic',
    'email': 'Email',
    'referral': 'Referral',
    'display': 'Display',
    'video': 'Video',
    'retargeting': 'Retargeting',
  };
  final m = medium.trim().toLowerCase();
  if (m.isEmpty) return '';
  final hit = known[m];
  if (hit != null) return hit;
  final words = medium.trim().replaceAll(RegExp(r'[-_]+'), ' ');
  return words[0].toUpperCase() + words.substring(1);
}

/// What `utm_term` and `utm_content` are CALLED on this platform.
///
/// Meta names the two levels below a campaign "ad set" and "ad";
/// Google's utm_term is the search keyword. Getting this wrong is not
/// cosmetic — it sends someone to look for an ad set that does not
/// exist.
({String term, String content}) _levelNames(String source) =>
    switch (source) {
      'meta-ads' => (term: 'Ad set', content: 'Ad'),
      'tiktok-ads' => (term: 'Ad group', content: 'Ad'),
      'linkedin-ads' => (term: 'Audience', content: 'Creative'),
      'google-ads' || 'microsoft-ads' => (
          term: 'Keyword',
          content: 'Ad variant'
        ),
      _ => (term: 'Term', content: 'Content'),
    };

/// A value that is nothing but a long run of digits is an ID, whatever
/// the tag it arrived in. Meta's `{{campaign.name}}` is often left as
/// the numeric id by whoever built the ad, and calling that "Campaign"
/// invites someone to search Ads Manager for a name that is a number.
bool _looksLikeId(String v) =>
    v.length >= 8 && RegExp(r'^[0-9]+$').hasMatch(v);

/// A stored value as the words on the screen: text as it is, a number as its
/// digits, anything else as nothing.
///
/// A cast here took the whole console down (23 Dec 2026): the website stores
/// the moment of the first click as a number, this file asked for text, and
/// every lead that came from the website threw while its window was built.
String _textOf(Object? v) => switch (v) {
      String() => v.trim(),
      num() => '$v',
      _ => '',
    };

/// The moment of the first click: milliseconds from the website, a date in
/// words from the console's own forms, a database time from an import.
DateTime? _momentOf(Object? v) {
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v.trim());
  try {
    final ms = v is num
        ? v.toInt()
        : v == null
            ? null
            : (v as dynamic).millisecondsSinceEpoch as int;
    return ms == null || ms <= 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms);
  } catch (_) {
    return null;
  }
}

/// Turns a stored `attribution` map into the rows a human reads.
///
/// Empty in, empty out — an organic lead shows no panel at all rather
/// than a panel full of dashes.
List<AttributionRow> attributionRows(Map<String, dynamic> attribution) {
  if (attribution.isEmpty) return const [];
  String s(String k) => _textOf(attribution[k]);
  final tags = attribution['utm'];
  final utm = <String, String>{
    if (tags is Map)
      for (final e in tags.entries) '${e.key}': _textOf(e.value),
  };
  final source = s('source');
  final names = _levelNames(source);
  final rows = <AttributionRow>[];
  void add(String label, String value) {
    if (value.trim().isNotEmpty) rows.add((label: label, value: value));
  }

  add('Came from', sourceLabel(source));
  add('Type', mediumLabel(utm['utm_medium'] ?? ''));

  // The campaign, by whichever name it arrived under. A numeric
  // utm_campaign is an id, and saying so is the difference between a
  // usable row and a confusing one.
  final campaign = s('campaign').isNotEmpty
      ? s('campaign')
      : (utm['utm_campaign'] ?? '');
  if (campaign.isNotEmpty) {
    add(_looksLikeId(campaign) ? 'Campaign ID' : 'Campaign', campaign);
  }
  // utm_id is Meta's own {{campaign.id}}. Shown separately, and only
  // when it is not simply repeating the line above.
  final id = utm['utm_id'] ?? '';
  if (id.isNotEmpty && id != campaign) add('Campaign ID', id);

  add(names.term, utm['utm_term'] ?? '');
  add(names.content, utm['utm_content'] ?? '');

  // The platform the click physically came from, when it differs from
  // the source we filed it under: utm_source=instagram on a meta-ads
  // lead is worth seeing, utm_source=facebook on the same is noise.
  final platform = utm['utm_source'] ?? '';
  if (platform.isNotEmpty &&
      sourceLabel(platform).toLowerCase() != sourceLabel(source).toLowerCase()) {
    add('Placement', sourceLabel(platform));
  }

  add('Landing page', s('landingPath'));
  add('Referring site', s('referrerHost'));
  // The click id is machine data — kept because it is the only way to
  // match a lead back to a click when the tags are missing, shown
  // because support occasionally needs to quote it, and truncated
  // because 90 characters of token wrecks the layout.
  final click = s('clickId');
  if (click.isNotEmpty) {
    add('Click ID', click.length > 44 ? '${click.substring(0, 44)}…' : click);
  }
  final at = _momentOf(attribution['at']);
  if (at != null) {
    final l = at.toLocal();
    add('First click',
        '${l.day.toString().padLeft(2, '0')}/'
        '${l.month.toString().padLeft(2, '0')}/${l.year}');
  }
  return rows;
}

/// A one-line digest for a list row: `Meta Ads · Ramadan Umrah`.
String attributionSummary(Map<String, dynamic> attribution) {
  final rows = attributionRows(attribution);
  if (rows.isEmpty) return '';
  return rows
      .where((r) =>
          r.label == 'Came from' ||
          r.label == 'Campaign' ||
          r.label == 'Campaign ID')
      .map((r) => r.value)
      .join(' · ');
}
