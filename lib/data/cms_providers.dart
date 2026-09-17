import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
import 'content/content_models.dart';
import 'content/visa_countries_data.dart';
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
      .map((d) {
    final data = d.data();
    // Arm the admin's WhatsApp-number override for every button in the
    // app. This provider is watched by the footer on every storefront
    // page, so the override is live before any button can be tapped;
    // a blank or too-short value leaves the built-in number standing.
    final wa = (data?['whatsapp'] as String? ?? '')
        .replaceAll(RegExp(r'[^0-9]'), '');
    AppConstants.runtimeWhatsappNumber =
        wa.length >= 11 ? wa : AppConstants.whatsappNumber;
    return data;
  });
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

/// Visa products — rates/tiers/requirements/covers, admin + Visa
/// department controlled. Firestore docs (keyed by slug) OVERRIDE the
/// built-in country list one by one, so editing a single visa in the
/// admin never hides the others; brand-new slugs are added alongside.
final visaProductsProvider = StreamProvider<List<VisaCountry>>((ref) {
  List<VisaCountry> merge(List<VisaCountry> overrides) {
    final bySlug = {for (final v in visaCountries) v.slug: v};
    for (final o in overrides) {
      bySlug[o.slug] = o;
    }
    final items = bySlug.values.toList()
      ..sort((a, b) {
        if (a.popular != b.popular) return a.popular ? -1 : 1;
        return a.country.compareTo(b.country);
      });
    return List<VisaCountry>.unmodifiable(items);
  }

  if (!FirebaseBootstrap.initialized) {
    return Stream.value(merge(const []));
  }
  return FirebaseFirestore.instance
      .collection('visas')
      .snapshots()
      .map((s) => merge([
            for (final d in s.docs) VisaCountry.fromMap(d.id, d.data()),
          ]));
});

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

// settings/seo used to be here, feeding a "SEO (browser title &
// description)" tab that said "Saved — live now." and changed nothing:
// the provider's only two readers in the whole repo were its own
// definition and the form prefilling itself. No storefront code and no
// prerender code has ever read that document, so every title and
// description typed into it for the life of the project went nowhere.
//
// The tab is gone rather than moved. Real per-route control is the
// `seoOverrides/{routeKey}` collection read by tool/seo/overrides.mjs at
// build time — the pattern promo.mjs and posts.mjs already use. Its
// rules block exists (firestore.rules: read by anyone, write on
// content.edit) and the prerenderer reads it; what does not exist yet
// is a console screen that writes it, so today an override is set in
// the Firebase console. Not a tab that says "Saved — live now" and
// changes nothing.
//
// The settings/seo DOCUMENT is left exactly where it is. Nothing is
// deleted from Firestore.
