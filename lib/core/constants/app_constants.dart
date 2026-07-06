/// Company-wide constants for MavensFly Travel & Tours.
abstract final class AppConstants {
  static const companyName = 'MavensFly Travel & Tours';
  static const companyLegalName = 'MavensFly Travel And Tours Pvt Ltd';
  static const tagline = 'Where Devotion Meets Destination';

  static const whatsappNumber = '923257359610';
  static const whatsappDisplay = '+92 325 7359610';
  static const whatsappUrl = 'https://wa.me/$whatsappNumber';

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
