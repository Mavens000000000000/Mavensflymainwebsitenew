/// Company-wide constants for MavensFly Travel & Tours.
abstract final class AppConstants {
  static const companyName = 'MavensFly Travel & Tours';
  static const companyLegalName = 'MavensFly Travel And Tours Pvt Ltd';
  static const tagline = 'Where Devotion Meets Destination';

  /// Trust badge — owner-confirmed 9 Nov 2026 (06:22 PKT): the company IS
  /// government-registered ("hm government registered hn"). Status ONLY:
  /// no licence number, no department, no "licensed" claim — those need
  /// the real DTS number via lib/core/constants/credentials.dart (see
  /// docs/COMPLIANCE.md). Rendered in the footer, the homepage hero
  /// trust strip, the Why Us band and the BookDirectRail; mirrored in
  /// tool/seo/routes.mjs (TRUST_LINE) and web/llms.txt.
  static const trustRegistered = 'Government Registered';

  static const whatsappNumber = '923257359610';
  /// The number, wrapped in a Unicode LTR isolate.
  ///
  /// In Urdu the page's base direction is right-to-left, and a phone
  /// number is a left-to-right run beginning with a neutral "+". Without
  /// an isolate the bidi algorithm reorders it: "+92 325 7359610"
  /// rendered as "7359610 325 92+" on the contact page and in the
  /// footer. A wrong phone number is not a cosmetic bug — it is the
  /// primary way this business is contacted, and a customer copying it
  /// gets a number that does not exist.
  ///
  /// U+2066 LEFT-TO-RIGHT ISOLATE … U+2069 POP DIRECTIONAL ISOLATE is
  /// the fix rather than a Directionality widget, because this constant
  /// is interpolated into sentences in a dozen places — "Call or WhatsApp
  /// $whatsappDisplay" — and an isolate travels with the string wherever
  /// it is embedded. Both characters are zero-width and invisible in LTR.
  static const whatsappDisplay = '\u2066+92 325 7359610\u2069';

  /// Admin override for the company WhatsApp number.
  ///
  /// The Website Content editor has always had a "WhatsApp number"
  /// field (settings/site.whatsapp) \u2014 and nothing read it, so saving a
  /// new number showed "live now" while every button kept the old one.
  /// siteSettingsProvider arms this the moment the site doc loads (the
  /// footer on every storefront page watches it); until then, and
  /// whenever the field is blank or malformed, the constant stands.
  static String runtimeWhatsappNumber = whatsappNumber;

  static String get whatsappUrl => 'https://wa.me/$runtimeWhatsappNumber';

  /// Registered office — and the canonical NAP (name, address, phone)
  /// for local search.
  ///
  /// Google ties a website to a Google Business Profile by matching
  /// these three, so the address has to be ON the site, and it has to
  /// match the profile and every directory listing character for
  /// character — "Rd" here against "Road" there weakens the match. Keep
  /// this in step with tool/seo/routes.mjs (OFFICE_ADDRESS) and
  /// docs/OWNER-TODO.md, which carry the same string for the schema and
  /// the directory submissions.
  static const officeStreet =
      '3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road';
  static const officeArea = 'Township, Block 1, Sector B1';
  static const officeCity = 'Lahore, Punjab 54770, PK';

  /// One-line form for footers and meta.
  static const officeOneLine =
      '$officeStreet, $officeArea, $officeCity';

  /// Opens the office location in the user's map app.
  static String get mapsUrl =>
      'https://www.google.com/maps/search/?api=1&query='
      '${Uri.encodeComponent('$companyLegalName, $officeStreet, $officeArea, Lahore')}';

  static const facebookUrl =
      'https://www.facebook.com/profile.php?id=61570379166128';
  static const instagramUrl =
      'https://www.instagram.com/mavensflytravelandtours/';
  static const tiktokUrl = 'https://www.tiktok.com/@mavensflytravel';

  static String whatsappUrlWithMessage(String message) =>
      '$whatsappUrl?text=${Uri.encodeComponent(message)}';
}
