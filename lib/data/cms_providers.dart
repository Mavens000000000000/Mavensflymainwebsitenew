import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase/firebase_bootstrap.dart';
import 'models/cms_models.dart';

/// Shared CMS streams — consumed by BOTH the public storefront (read) and
/// the admin portal (read/write). Every public consumer keeps a built-in
/// fallback so an empty CMS never breaks the site.

Stream<List<T>> _col<T>(
  String collection,
  T Function(String id, Map<String, dynamic>) fromMap, {
  int Function(T, T)? sort,
}) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  // No Firestore orderBy: a missing sort field would silently EXCLUDE the
  // document from results. Read everything, sort in the app.
  return FirebaseFirestore.instance
      .collection(collection)
      .snapshots()
      .map((s) {
    final items =
        s.docs.map((d) => fromMap(d.id, d.data())).toList();
    if (sort != null) items.sort(sort);
    return List<T>.unmodifiable(items);
  });
}

int _byOrder(dynamic a, dynamic b) =>
    ((a.order as int?) ?? 0).compareTo((b.order as int?) ?? 0);

final categoriesProvider = StreamProvider<List<ServiceCategory>>(
    (ref) => _col('categories', ServiceCategory.fromMap, sort: _byOrder));

final servicesProvider = StreamProvider<List<ServiceItem>>(
    (ref) => _col('services', ServiceItem.fromMap, sort: _byOrder));

final rateOptionsProvider = StreamProvider<List<RateOption>>(
    (ref) => _col('rates', RateOption.fromMap, sort: _byOrder));

final reviewsProvider = StreamProvider<List<Review>>(
    (ref) => _col('reviews', Review.fromMap, sort: _byOrder));

final faqsProvider = StreamProvider<List<FaqDoc>>(
    (ref) => _col('faqs', FaqDoc.fromMap, sort: _byOrder));

final offersProvider = StreamProvider<List<Offer>>(
    (ref) => _col('offers', Offer.fromMap, sort: _byOrder));

final postsProvider = StreamProvider<List<Post>>((ref) => _col(
    'posts',
    Post.fromMap,
    sort: (a, b) => (b.publishedAt ?? DateTime(2000))
        .compareTo(a.publishedAt ?? DateTime(2000))));


/// settings/site — footer/contact/company/social overrides.
final siteSettingsProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/site')
      .snapshots()
      .map((d) => d.data());
});

/// settings/hero — homepage hero text overrides.
final heroSettingsProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/hero')
      .snapshots()
      .map((d) => d.data());
});

/// Airlines shown in the partners section.
final airlinesProvider = StreamProvider<List<Airline>>(
    (ref) => _col('airlines', Airline.fromMap, sort: _byOrder));

/// Required booking documents (admin-configurable).
final docRequirementsProvider = StreamProvider<List<DocRequirement>>(
    (ref) => _col('docRequirements', DocRequirement.fromMap,
        sort: _byOrder));

/// settings/pricing — taxPct, discountPct for the booking calculator.
final pricingSettingsProvider =
    StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/pricing')
      .snapshots()
      .map((d) => d.data());
});

/// Admin-defined assistant automation rules.
final botRulesProvider = StreamProvider<List<BotRule>>(
    (ref) => _col('botRules', BotRule.fromMap, sort: _byOrder));

/// settings/bot — assistant greeting/fallback/enabled.
final botSettingsProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/bot')
      .snapshots()
      .map((d) => d.data());
});

/// settings/seo — browser title / description overrides.
final seoSettingsProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/seo')
      .snapshots()
      .map((d) => d.data());
});
