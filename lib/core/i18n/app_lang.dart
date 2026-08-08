import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Supported UI languages. Urdu renders right-to-left automatically via
/// MaterialApp locale. The brand tagline stays English by design
/// (brand-locked); long-form page content is English-first and gains Urdu
/// via the admin panel over time.
enum AppLang {
  en('English'),
  ur('اردو'),
  ar('العربية'),
  tr('Türkçe'),
  id('Bahasa Indonesia'),
  ms('Bahasa Melayu'),
  bn('বাংলা'),
  fr('Français');

  const AppLang(this.native);

  /// Languages whose paragraphs read right to left.
  bool get isRtl => this == AppLang.ur || this == AppLang.ar;

  /// The language's own name, for the picker.
  final String native;
}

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
    if (lang.index < 2) return entry[lang.index];
    // Newer languages translate the high-traffic keys first and fall
    // back to English elsewhere — the site is never broken mid-rollout.
    final translated = _extra[lang]?[key];
    if (translated != null) return translated;
    // An English fallback inside an RTL language is English text being
    // given a right-to-left paragraph, which moves its full stop to the
    // wrong end: "unforgettable." reads ".unforgettable". Isolating the
    // run pins it left-to-right until a real translation exists.
    return lang.isRtl ? ltr(entry[0]) : entry[0];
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

/// Per-language overrides for the newer languages — the keys travelers
/// see first (navigation, hero, core CTAs). Everything else falls back
/// to English until translated via this table.
const _extra = <AppLang, Map<String, String>>{
  AppLang.ar: {
    'nav.home': 'الرئيسية',
    'nav.umrah': 'العمرة',
    'nav.tours': 'الجولات',
    'nav.destinations': 'الوجهات',
    'nav.visas': 'التأشيرات',
    'nav.guides': 'الأدلة',
    'nav.about': 'من نحن',
    'nav.whatsapp': 'راسلنا واتساب',
    'nav.chat': 'دردشة',
    'hero.title': 'رحلتك المقدسة،\nمخططة بإتقان',
    'hero.subtitle':
        'باقات العمرة، الجولات الدولية، تذاكر الطيران والتأشيرات. '
        'عناية واهتمام، وثقة العائلات في باكستان وحول العالم.',
    'hero.ctaUmrah': 'استكشف باقات العمرة',
    'hero.ctaTours': 'تصفح الجولات',
    'bar.call': 'اتصل',
    'bar.packages': 'الباقات',
    'common.from': 'ابتداءً من',
    'home.featured.title': 'رحلات مختارة',
    'home.services.title': 'كل التفاصيل بعناية',
    'home.why.title': 'سافر مع من يهتم بك',
    'home.reviews.title': 'كلمات مسافرينا',
    'home.cta.title': 'هل أنت مستعد لتخطيط رحلتك؟',
    'home.cta.subtitle': 'راسلنا على واتساب — نرد خلال دقائق.',
    'home.faq.title': 'أسئلة وأجوبة',
  },
  AppLang.tr: {
    'nav.home': 'Ana Sayfa',
    'nav.umrah': 'Umre',
    'nav.tours': 'Turlar',
    'nav.destinations': 'Destinasyonlar',
    'nav.visas': 'Vizeler',
    'nav.guides': 'Rehberler',
    'nav.about': 'Hakkımızda',
    'nav.whatsapp': 'WhatsApp\'tan Yazın',
    'nav.chat': 'Sohbet',
    'hero.title': 'Kutsal Yolculuğunuz,\nKusursuzca Planlandı',
    'hero.subtitle':
        'Umre paketleri, uluslararası turlar, uçak biletleri ve vize '
        'hizmetleri. Özenle hazırlanır; dünyanın dört bir yanındaki '
        'ailelerin güveniyle.',
    'hero.ctaUmrah': 'Umre Paketlerini Keşfet',
    'hero.ctaTours': 'Turlara Göz At',
    'bar.call': 'Ara',
    'bar.packages': 'Paketler',
    'common.from': 'Başlangıç',
    'home.featured.title': 'Seçkin Yolculuklar',
    'home.services.title': 'Her Ayrıntı Düşünüldü',
    'home.why.title': 'Önemseyenlerle Seyahat Edin',
    'home.reviews.title': 'Yolcularımızın Yorumları',
    'home.cta.title': 'Yolculuğunuzu planlamaya hazır mısınız?',
    'home.cta.subtitle':
        'WhatsApp\'tan yazın — dakikalar içinde yanıt veriyoruz.',
    'home.faq.title': 'Sorular ve Cevaplar',
  },
  AppLang.id: {
    'nav.home': 'Beranda',
    'nav.umrah': 'Umrah',
    'nav.tours': 'Tur',
    'nav.destinations': 'Destinasi',
    'nav.visas': 'Visa',
    'nav.guides': 'Panduan',
    'nav.about': 'Tentang Kami',
    'nav.whatsapp': 'WhatsApp Kami',
    'nav.chat': 'Obrolan',
    'hero.title': 'Perjalanan Suci Anda,\nDirencanakan Sempurna',
    'hero.subtitle':
        'Paket umrah, tur internasional, tiket pesawat dan layanan '
        'visa. Disiapkan dengan teliti, dipercaya keluarga di seluruh '
        'dunia.',
    'hero.ctaUmrah': 'Lihat Paket Umrah',
    'hero.ctaTours': 'Jelajahi Tur',
    'bar.call': 'Telepon',
    'bar.packages': 'Paket',
    'common.from': 'Mulai',
    'home.featured.title': 'Perjalanan Pilihan',
    'home.services.title': 'Setiap Detail Terurus',
    'home.why.title': 'Bepergian dengan yang Peduli',
    'home.reviews.title': 'Kata Para Pelanggan',
    'home.cta.title': 'Siap merencanakan perjalanan Anda?',
    'home.cta.subtitle':
        'Hubungi kami di WhatsApp — dibalas dalam hitungan menit.',
    'home.faq.title': 'Tanya Jawab',
  },
  AppLang.ms: {
    'nav.home': 'Laman Utama',
    'nav.umrah': 'Umrah',
    'nav.tours': 'Lawatan',
    'nav.destinations': 'Destinasi',
    'nav.visas': 'Visa',
    'nav.guides': 'Panduan',
    'nav.about': 'Tentang Kami',
    'nav.whatsapp': 'WhatsApp Kami',
    'nav.chat': 'Sembang',
    'hero.title': 'Perjalanan Suci Anda,\nDirancang Sempurna',
    'hero.subtitle':
        'Pakej umrah, lawatan antarabangsa, tiket penerbangan dan '
        'khidmat visa. Disediakan dengan teliti, dipercayai keluarga '
        'di seluruh dunia.',
    'hero.ctaUmrah': 'Lihat Pakej Umrah',
    'hero.ctaTours': 'Terokai Lawatan',
    'bar.call': 'Hubungi',
    'bar.packages': 'Pakej',
    'common.from': 'Dari',
    'home.featured.title': 'Perjalanan Pilihan',
    'home.services.title': 'Setiap Perincian Diurus',
    'home.why.title': 'Mengembara dengan yang Prihatin',
    'home.reviews.title': 'Kata Pelanggan Kami',
    'home.cta.title': 'Bersedia merancang perjalanan anda?',
    'home.cta.subtitle':
        'WhatsApp kami — dibalas dalam beberapa minit.',
    'home.faq.title': 'Soal Jawab',
  },
  AppLang.bn: {
    'nav.home': 'হোম',
    'nav.umrah': 'ওমরাহ',
    'nav.tours': 'ট্যুর',
    'nav.destinations': 'গন্তব্য',
    'nav.visas': 'ভিসা',
    'nav.guides': 'গাইড',
    'nav.about': 'আমাদের সম্পর্কে',
    'nav.whatsapp': 'হোয়াটসঅ্যাপ করুন',
    'nav.chat': 'চ্যাট',
    'hero.title': 'আপনার পবিত্র সফর,\nনিখুঁত পরিকল্পনায়',
    'hero.subtitle':
        'ওমরাহ প্যাকেজ, আন্তর্জাতিক ট্যুর, বিমান টিকিট ও ভিসা সহায়তা। '
        'যত্নে তৈরি, বিশ্বজুড়ে পরিবারের আস্থায়।',
    'hero.ctaUmrah': 'ওমরাহ প্যাকেজ দেখুন',
    'hero.ctaTours': 'ট্যুর দেখুন',
    'bar.call': 'কল',
    'bar.packages': 'প্যাকেজ',
    'common.from': 'শুরু',
    'home.featured.title': 'বাছাই করা সফর',
    'home.services.title': 'প্রতিটি খুঁটিনাটি যত্নে',
    'home.why.title': 'যারা যত্ন নেয় তাদের সাথে ভ্রমণ',
    'home.reviews.title': 'আমাদের যাত্রীদের কথা',
    'home.cta.title': 'আপনার সফর পরিকল্পনার জন্য প্রস্তুত?',
    'home.cta.subtitle': 'হোয়াটসঅ্যাপে বার্তা দিন — মিনিটেই উত্তর।',
    'home.faq.title': 'প্রশ্ন ও উত্তর',
  },
  AppLang.fr: {
    'nav.home': 'Accueil',
    'nav.umrah': 'Omra',
    'nav.tours': 'Circuits',
    'nav.destinations': 'Destinations',
    'nav.visas': 'Visas',
    'nav.guides': 'Guides',
    'nav.about': 'À propos',
    'nav.whatsapp': 'WhatsApp',
    'nav.chat': 'Chat',
    'hero.title': 'Votre Voyage Sacré,\nPlanifié à la Perfection',
    'hero.subtitle':
        'Forfaits Omra, circuits internationaux, billets d\'avion et '
        'visas. Préparés avec soin, avec la confiance des familles du '
        'monde entier.',
    'hero.ctaUmrah': 'Découvrir les forfaits Omra',
    'hero.ctaTours': 'Voir les circuits',
    'bar.call': 'Appeler',
    'bar.packages': 'Forfaits',
    'common.from': 'Dès',
    'home.featured.title': 'Voyages Sélectionnés',
    'home.services.title': 'Chaque Détail Maîtrisé',
    'home.why.title': 'Voyagez Bien Entourés',
    'home.reviews.title': 'Avis de Nos Voyageurs',
    'home.cta.title': 'Prêt à planifier votre voyage ?',
    'home.cta.subtitle':
        'Écrivez-nous sur WhatsApp — réponse en quelques minutes.',
    'home.faq.title': 'Questions, Réponses',
  },
};

/// Wraps a left-to-right run so the bidi algorithm cannot reorder it.
///
/// In Urdu the page's base direction is right-to-left, and any string
/// made of digits, Latin words and neutral characters gets reordered by
/// the Unicode bidi algorithm — correctly, by spec, and wrongly for the
/// reader. Measured on /umrah-packages in Urdu:
///
///     "9 nights / 10 days"  rendered as  "nights / 10 days 9"
///     "8–12 nights"         rendered as  "nights 12–8"
///     "13+"                 rendered as  "+13"
///     "500k +"              rendered as  "+ 500k"
///
/// The last two are not merely odd, they are wrong: "+13" and "13+" mean
/// different things on a filter chip, and a range that reads "12–8" is
/// nonsense.
///
/// U+2066 LEFT-TO-RIGHT ISOLATE … U+2069 POP DIRECTIONAL ISOLATE pins the
/// run's direction and isolates it from its surroundings. Both characters
/// are zero-width, so English is byte-identical in appearance. This is the
/// same fix applied to the phone number in AppConstants, hoisted into a
/// helper because it is needed anywhere a number meets a word.
String ltr(String s) => '\u2066$s\u2069';
