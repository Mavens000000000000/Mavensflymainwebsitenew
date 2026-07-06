/// Curated, license-free placeholder photography (Unsplash CDN) —
/// replaced by the owner's real photos once the admin panel is live.
/// Every consumer must render a graceful fallback if the network image fails.
abstract final class BrandImages {
  static const _base = 'https://images.unsplash.com';
  static const _card = '?auto=format&fit=crop&w=1000&q=70';
  static const _wide = '?auto=format&fit=crop&w=1920&q=75';

  /// Masjid an-Nabawi, golden hour — homepage hero.
  static const heroNabawi = '$_base/photo-1591604129939-f1efa4d9f7fa$_wide';

  /// Blue-domed mosque aerial.
  static const mosqueBlueDomes =
      '$_base/photo-1519817650390-64a93db51149$_card';

  /// Sheikh Zayed Grand Mosque, blue hour reflection.
  static const mosqueSheikhZayed =
      '$_base/photo-1512632578888-169bbbc64f33$_card';

  /// Blue Mosque, Istanbul, sunset.
  static const mosqueBlueIstanbul =
      '$_base/photo-1541432901042-2d8bd64b4a9b$_card';

  /// Paris, Eiffel Tower at dusk.
  static const parisDusk = '$_base/photo-1502602898657-3e91760cbb34$_card';

  /// Airplane wing above sunset clouds.
  static const wingSunset = '$_base/photo-1436491865332-7a61a109cc05$_card';

  // Wide variants for page banners.
  static const bannerMosqueDomes =
      '$_base/photo-1519817650390-64a93db51149$_wide';
  static const bannerParis = '$_base/photo-1502602898657-3e91760cbb34$_wide';
  static const bannerWing = '$_base/photo-1436491865332-7a61a109cc05$_wide';
  static const bannerSheikhZayed =
      '$_base/photo-1512632578888-169bbbc64f33$_wide';
}
