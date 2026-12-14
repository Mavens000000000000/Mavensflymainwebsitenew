/// The Website department's media library: image links kept by name.
library;

/// One library image: its current link and the links it replaced.
class SiteMedia {
  const SiteMedia(this.name, this.url, this.previous);
  final String name, url;
  final List<String> previous;
  Map<String, Object?> toMap() =>
      {'name': name, 'url': url, 'previous': previous};
}

List<SiteMedia> cleanMedia(Object? raw) => [
      if (raw is List)
        for (final r in raw)
          if (r is Map && '${r['url'] ?? ''}'.trim().startsWith('http'))
            SiteMedia('${r['name'] ?? ''}'.trim(), '${r['url']}'.trim(), [
              if (r['previous'] is List)
                for (final p in r['previous'] as List) '$p',
            ]),
    ];
