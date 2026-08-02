/// Company-wide constants for MavensFly Travel & Tours.
abstract final class AppConstants {
  static const companyName = 'MavensFly Travel & Tours';
  static const companyLegalName = 'MavensFly Travel And Tours Pvt Ltd';
  static const tagline = 'Where Devotion Meets Destination';

  static const whatsappNumber = '923257359610';
  static const whatsappDisplay = '+92 325 7359610';
  static const whatsappUrl = 'https://wa.me/$whatsappNumber';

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
  static const officeCity = 'Lahore 54770, Punjab, Pakistan';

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

  /// Separate, already-existing B2B agent portal (not part of this app).
  static const b2bPortalUrl = 'https://mavensflyagents.com/';

  static String whatsappUrlWithMessage(String message) =>
      '$whatsappUrl?text=${Uri.encodeComponent(message)}';
}
