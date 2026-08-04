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

  // ── Destination photography ─────────────────────────────────────────
  // Every ID below was downloaded and viewed before being committed.
  // A URL returning 200 proves only that a file exists, not that it
  // shows the city named next to it — and a photo of the wrong place on
  // a pilgrimage or destination page is worse than the geometric
  // fallback it replaces. Four candidates were rejected on sight: a cup
  // of coffee for Taif, a washed-out daytime crop for Kuala Lumpur, an
  // underexposed treeline for Phuket, and an ambiguous jetty for
  // Switzerland.
  static const jeddah = '$_base/photo-1699954669485-812988f5c2db$_card';
  static const taif = '$_base/photo-1617335908194-7d0b7c2b7729$_card';
  static const cappadocia =
      '$_base/photo-1695415683093-ae5f213ea898$_card';
  static const doha = '$_base/photo-1642331650537-84e9fa8cad5e$_card';
  static const cairo = '$_base/photo-1576904758219-499e790abe6c$_card';
  static const kualaLumpur =
      '$_base/photo-1592446559204-70a0362cf451$_card';
  static const langkawi = '$_base/photo-1570533459920-076b827c7b69$_card';
  static const bangkok = '$_base/photo-1563492065599-3520f775eeed$_card';
  static const phuket = '$_base/photo-1697160527165-b8c94eabcff7$_card';
  static const maldives = '$_base/photo-1697898109604-e06e88b15271$_card';
  static const singapore = '$_base/photo-1525625293386-3f8f99389edd$_card';
  static const london = '$_base/photo-1599676603816-0f92b2d713d2$_card';
  static const switzerland =
      '$_base/photo-1719257294906-5514e341a9da$_card';
}
