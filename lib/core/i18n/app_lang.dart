import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Supported UI languages. Urdu renders right-to-left automatically via
/// MaterialApp locale. The brand tagline stays English by design
/// (brand-locked); long-form page content is English-first and gains Urdu
/// via the admin panel over time.
enum AppLang { en, ur }

class LangNotifier extends Notifier<AppLang> {
  @override
  AppLang build() => AppLang.en;

  void set(AppLang lang) => state = lang;
  void toggle() => state = state == AppLang.en ? AppLang.ur : AppLang.en;
}

final langProvider =
    NotifierProvider<LangNotifier, AppLang>(LangNotifier.new);

/// Lightweight string table: key → [english, urdu].
abstract final class L {
  static String t(AppLang lang, String key) {
    final entry = _strings[key];
    if (entry == null) return key;
    return entry[lang.index];
  }

  static const _strings = <String, List<String>>{
    // Navigation
    'nav.home': ['Home', 'ہوم'],
    'nav.umrah': ['Umrah', 'عمرہ پیکجز'],
    'nav.tours': ['Tours', 'ٹورز'],
    'nav.destinations': ['Destinations', 'مقامات'],
    'nav.visas': ['Visas', 'ویزا سروس'],
    'nav.guides': ['Guides', 'رہنما مضامین'],
    'nav.about': ['About', 'ہمارا تعارف'],
    'nav.whatsapp': ['WhatsApp Us', 'واٹس ایپ کریں'],
    'nav.chat': ['Chat', 'چیٹ'],

    // Home — hero
    'hero.title': [
      'Your Sacred Journey,\nPlanned to Perfection',
      'آپ کا مقدس سفر،\nبہترین منصوبہ بندی کے ساتھ'
    ],
    'hero.subtitle': [
      'Umrah packages, international tours, air tickets and visa '
          'assistance. Crafted with care, delivered with devotion, '
          'trusted by families in Pakistan and overseas.',
      'عمرہ پیکجز، بین الاقوامی ٹورز، ہوائی ٹکٹ اور ویزا سروس۔ خلوص اور '
          'محبت کے ساتھ، پاکستان اور بیرونِ ملک خاندانوں کا اعتماد۔'
    ],
    'hero.ctaUmrah': ['Explore Umrah Packages', 'عمرہ پیکجز دیکھیں'],
    'hero.ctaTours': ['Browse Tours', 'ٹورز دیکھیں'],

    // Home — sections
    'home.featured.eyebrow': ['Curated for you', 'آپ کے لیے منتخب'],
    'home.featured.title': ['Featured Journeys', 'نمایاں سفر'],
    'home.featured.subtitle': [
      'Hand-picked Umrah packages and tours our travelers book again and '
          'again.',
      'منتخب عمرہ پیکجز اور ٹورز جو ہمارے مسافر بار بار بک کرتے ہیں۔'
    ],
    'home.services.eyebrow': ['What we do', 'ہماری خدمات'],
    'home.services.title': ['Every Detail, Handled', 'ہر تفصیل کا خیال'],
    'home.services.subtitle': [
      'From your first inquiry to your safe return home — one team, one '
          'standard of care.',
      'پہلے رابطے سے بخیریت واپسی تک — ایک ٹیم، ایک معیار۔'
    ],
    'home.why.eyebrow': ['Why MavensFly', 'میونز فلائی کیوں؟'],
    'home.why.title': [
      'Travel With People Who Care',
      'ان کے ساتھ سفر کریں جنہیں آپ کی پرواہ ہے'
    ],
    'home.reviews.eyebrow': ['Traveler stories', 'مسافروں کے تاثرات'],
    'home.reviews.title': [
      'Words From Our Travelers',
      'ہمارے مسافروں کی زبانی'
    ],
    'home.cta.title': [
      'Ready to plan your journey?',
      'اپنے سفر کی منصوبہ بندی کے لیے تیار ہیں؟'
    ],
    'home.cta.subtitle': [
      'Message us on WhatsApp — we reply within minutes.',
      'واٹس ایپ پر پیغام بھیجیں — چند منٹ میں جواب پائیں۔'
    ],

    // Common / cards
    'common.from': ['FROM', 'قیمت از'],
    'common.details': ['Details', 'تفصیل'],
    'common.bookOnline': ['Book Online', 'آن لائن بکنگ'],
    'common.bookWhatsapp': ['Book via WhatsApp', 'واٹس ایپ سے بک کریں'],
    'common.perPerson': ['per person', 'فی کس'],
    'common.startingFrom': ['Starting from', 'قیمت شروع'],

    // Conversion bar / calls
    'bar.call': ['Call Now', 'کال کریں'],
    'bar.packages': ['Packages', 'پیکجز'],

    // Home — new premium sections
    'home.rates.eyebrow': ['Transparent pricing', 'شفاف قیمتیں'],
    'home.rates.title': ['Today\'s Indicative Rates', 'آج کے تخمینی نرخ'],
    'home.rates.subtitle': [
      'Live rates change daily with airlines and hotels — message us for '
          'an exact same-day quote.',
      'نرخ روزانہ تبدیل ہوتے ہیں — درست قیمت کے لیے ابھی رابطہ کریں۔'
    ],
    'home.process.eyebrow': ['Simple by design', 'آسان طریقہ کار'],
    'home.process.title': ['From Inquiry to Boarding Pass',
        'رابطے سے بورڈنگ پاس تک'],
    'home.faq.eyebrow': ['Good to know', 'اہم معلومات'],
    'home.faq.title': ['Questions, Answered', 'سوالات کے جوابات'],
    'home.partners': ['We fly with the airlines you trust',
        'قابلِ اعتماد ایئرلائنز کے ساتھ'],

    // Footer
    'footer.explore': ['EXPLORE', 'دریافت کریں'],
    'footer.company': ['COMPANY', 'کمپنی'],
    'footer.contact': ['CONTACT', 'رابطہ'],
    'footer.blurb': [
      'Umrah packages, international tours, visa assistance and a '
          'dedicated travel assistant — all under one roof.',
      'عمرہ پیکجز، بین الاقوامی ٹورز، ویزا سروس اور ذاتی ٹریول اسسٹنٹ — '
          'سب کچھ ایک چھت تلے۔'
    ],
  };
}
