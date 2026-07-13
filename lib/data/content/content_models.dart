// Structured content models. Today the entries live as Dart constants;
// once the admin panel ships they move to Firestore `content` collections
// with the same field shapes (that's why every model has fromMap/toMap).

class Destination {
  const Destination({
    required this.slug,
    required this.name,
    required this.country,
    required this.region,
    required this.tagline,
    required this.overview,
    required this.highlights,
    required this.bestTime,
    this.visaNote,
    this.imageUrl,
  });

  final String slug;
  final String name;
  final String country;
  final String region; // 'holy-cities' | 'middle-east' | 'asia' | 'europe'
  final String tagline;
  final String overview;
  final List<String> highlights;
  final String bestTime;
  final String? visaNote;
  final String? imageUrl;

  Map<String, dynamic> toMap() => {
        'name': name,
        'country': country,
        'region': region,
        'tagline': tagline,
        'overview': overview,
        'highlights': highlights,
        'bestTime': bestTime,
        'visaNote': visaNote,
        'imageUrl': imageUrl,
      };

  factory Destination.fromMap(String slug, Map<String, dynamic> map) =>
      Destination(
        slug: slug,
        name: map['name'] ?? '',
        country: map['country'] ?? '',
        region: map['region'] ?? '',
        tagline: map['tagline'] ?? '',
        overview: map['overview'] ?? '',
        highlights: List<String>.from(map['highlights'] ?? const []),
        bestTime: map['bestTime'] ?? '',
        visaNote: map['visaNote'],
        imageUrl: map['imageUrl'],
      );
}

/// One duration-based visa price tier ("30 days" → PKR 25,000). Visas
/// commonly price by length of stay — the admin manages these per visa.
class VisaTier {
  const VisaTier({required this.label, required this.pricePkr});

  final String label;
  final int pricePkr;

  Map<String, dynamic> toMap() => {'label': label, 'pricePkr': pricePkr};

  factory VisaTier.fromMap(Map<String, dynamic> m) => VisaTier(
        label: m['label'] as String? ?? '',
        pricePkr: (m['pricePkr'] as num?)?.toInt() ?? 0,
      );
}

class VisaCountry {
  const VisaCountry({
    required this.slug,
    required this.country,
    required this.visaType,
    required this.processingTime,
    required this.stayLength,
    required this.requirements,
    required this.overview,
    this.notes,
    this.popular = false,
    this.imageUrl,
    this.tiers = const [],
    this.enabled = true,
  });

  final String slug;
  final String country;
  final String visaType;
  final String processingTime;
  final String stayLength;
  final List<String> requirements;
  final String overview;
  final String? notes;
  final bool popular;
  final String? imageUrl;

  /// Duration-based rates, admin-controlled. Empty = "quoted on inquiry".
  final List<VisaTier> tiers;
  final bool enabled;

  /// Lowest tier price for "From PKR X" on cards; null when no tiers.
  int? get fromPricePkr => tiers.isEmpty
      ? null
      : tiers.map((t) => t.pricePkr).reduce((a, b) => a < b ? a : b);

  Map<String, dynamic> toMap() => {
        'country': country,
        'visaType': visaType,
        'processingTime': processingTime,
        'stayLength': stayLength,
        'requirements': requirements,
        'overview': overview,
        'notes': notes,
        'popular': popular,
        'imageUrl': imageUrl,
        'tiers': [for (final t in tiers) t.toMap()],
        'enabled': enabled,
      };

  factory VisaCountry.fromMap(String slug, Map<String, dynamic> map) =>
      VisaCountry(
        slug: slug,
        country: map['country'] ?? '',
        visaType: map['visaType'] ?? '',
        processingTime: map['processingTime'] ?? '',
        stayLength: map['stayLength'] ?? '',
        requirements: List<String>.from(map['requirements'] ?? const []),
        overview: map['overview'] ?? '',
        notes: map['notes'],
        popular: map['popular'] ?? false,
        imageUrl: map['imageUrl'],
        tiers: [
          for (final t in (map['tiers'] as List? ?? const []))
            if (t is Map) VisaTier.fromMap(Map<String, dynamic>.from(t)),
        ],
        enabled: map['enabled'] as bool? ?? true,
      );
}

class GuideSection {
  const GuideSection(this.heading, this.body);
  final String heading;
  final String body;

  Map<String, dynamic> toMap() => {'heading': heading, 'body': body};
  factory GuideSection.fromMap(Map<String, dynamic> map) =>
      GuideSection(map['heading'] ?? '', map['body'] ?? '');
}

class Guide {
  const Guide({
    required this.slug,
    required this.title,
    required this.tagline,
    required this.category,
    required this.sections,
    this.imageUrl,
  });

  final String slug;
  final String title;
  final String tagline;
  final String category; // 'umrah' | 'travel'
  final List<GuideSection> sections;
  final String? imageUrl;

  Map<String, dynamic> toMap() => {
        'title': title,
        'tagline': tagline,
        'category': category,
        'sections': sections.map((s) => s.toMap()).toList(),
        'imageUrl': imageUrl,
      };

  factory Guide.fromMap(String slug, Map<String, dynamic> map) => Guide(
        slug: slug,
        title: map['title'] ?? '',
        tagline: map['tagline'] ?? '',
        category: map['category'] ?? 'travel',
        sections: [
          for (final s in (map['sections'] as List? ?? const []))
            GuideSection.fromMap(Map<String, dynamic>.from(s)),
        ],
        imageUrl: map['imageUrl'],
      );
}

class StaticPage {
  const StaticPage({
    required this.slug,
    required this.title,
    required this.tagline,
    required this.sections,
  });

  final String slug;
  final String title;
  final String tagline;
  final List<GuideSection> sections;
}

class FaqItem {
  const FaqItem(this.question, this.answer, {this.category = 'General'});
  final String question;
  final String answer;
  final String category;
}
