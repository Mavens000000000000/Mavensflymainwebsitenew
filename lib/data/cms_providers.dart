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
  String orderBy = 'order',
  bool descending = false,
}) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection(collection)
      .orderBy(orderBy, descending: descending)
      .snapshots()
      .map((s) => s.docs
          .map((d) => fromMap(d.id, d.data()))
          .toList(growable: false));
}

final categoriesProvider = StreamProvider<List<ServiceCategory>>(
    (ref) => _col('categories', ServiceCategory.fromMap));

final servicesProvider = StreamProvider<List<ServiceItem>>(
    (ref) => _col('services', ServiceItem.fromMap));

final rateOptionsProvider =
    StreamProvider<List<RateOption>>((ref) => _col('rates', RateOption.fromMap));

final reviewsProvider =
    StreamProvider<List<Review>>((ref) => _col('reviews', Review.fromMap));

final faqsProvider =
    StreamProvider<List<FaqDoc>>((ref) => _col('faqs', FaqDoc.fromMap));

final offersProvider =
    StreamProvider<List<Offer>>((ref) => _col('offers', Offer.fromMap));

final postsProvider = StreamProvider<List<Post>>((ref) =>
    _col('posts', Post.fromMap, orderBy: 'publishedAt', descending: true));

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

/// Admin-defined assistant automation rules.
final botRulesProvider =
    StreamProvider<List<BotRule>>((ref) => _col('botRules', BotRule.fromMap));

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
