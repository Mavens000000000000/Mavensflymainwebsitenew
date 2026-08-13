/// Web build of the campaign SEO applier.
///
/// The admin has always been able to TYPE the SEO title, description
/// and OG image — and the public page never applied any of it to the
/// document head, so every campaign shared on WhatsApp or indexed by
/// Google carried the app shell's generic tags. This writes them for
/// real: title, meta description, canonical, Open Graph + Twitter
/// card, and a robots noindex when the page is disabled or the admin
/// asked for one.
///
/// Idempotent: campaign-owned tags carry data-mf-campaign="1" and are
/// replaced, never duplicated, on re-navigation.
library;

import 'package:web/web.dart' as web;

void _upsert(String selector, String tag,
    Map<String, String> attrs) {
  var el = web.document
      .querySelector('$selector[data-mf-campaign="1"]');
  el ??= () {
    final created = web.document.createElement(tag);
    created.setAttribute('data-mf-campaign', '1');
    web.document.head?.append(created);
    return created;
  }();
  for (final e in attrs.entries) {
    el.setAttribute(e.key, e.value);
  }
}

void applyCampaignSeo({
  required String title,
  String description = '',
  String canonical = '',
  String ogTitle = '',
  String ogDescription = '',
  String ogImage = '',
  bool noindex = false,
}) {
  if (title.isNotEmpty) web.document.title = title;
  if (description.isNotEmpty) {
    _upsert('meta[name="description"]', 'meta',
        {'name': 'description', 'content': description});
  }
  if (canonical.isNotEmpty) {
    _upsert('link[rel="canonical"]', 'link',
        {'rel': 'canonical', 'href': canonical});
  }
  final ot = ogTitle.isNotEmpty ? ogTitle : title;
  if (ot.isNotEmpty) {
    _upsert('meta[property="og:title"]', 'meta',
        {'property': 'og:title', 'content': ot});
    _upsert('meta[name="twitter:title"]', 'meta',
        {'name': 'twitter:title', 'content': ot});
  }
  final od = ogDescription.isNotEmpty ? ogDescription : description;
  if (od.isNotEmpty) {
    _upsert('meta[property="og:description"]', 'meta',
        {'property': 'og:description', 'content': od});
    _upsert('meta[name="twitter:description"]', 'meta',
        {'name': 'twitter:description', 'content': od});
  }
  if (ogImage.isNotEmpty) {
    _upsert('meta[property="og:image"]', 'meta',
        {'property': 'og:image', 'content': ogImage});
    _upsert('meta[name="twitter:image"]', 'meta',
        {'name': 'twitter:image', 'content': ogImage});
    _upsert('meta[name="twitter:card"]', 'meta',
        {'name': 'twitter:card', 'content': 'summary_large_image'});
  }
  _upsert('meta[property="og:type"]', 'meta',
      {'property': 'og:type', 'content': 'website'});
  // A disabled campaign must not stay in the index pointing at a
  // "promotion ended" screen — but never touch the tag for live pages
  // beyond declaring them indexable.
  _upsert('meta[name="robots"]', 'meta', {
    'name': 'robots',
    'content': noindex ? 'noindex, nofollow' : 'index, follow',
  });
}
