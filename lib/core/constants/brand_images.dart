/// Curated, license-free placeholder photography (Unsplash CDN) —
/// replaced by the owner's real photos once the admin panel is live.
/// Every consumer must render a graceful fallback if the network image fails.
abstract final class BrandImages {
  static const _base = 'https://images.unsplash.com';
  static const _card = '?auto=format&fit=crop&w=1000&q=70';
  static const _wide = '?auto=format&fit=crop&w=1920&q=75';

  /// The homepage hero only — deliberately NOT `_wide`.
  ///
  /// That one photograph is treated differently from every other on the
  /// site: it is full-bleed, it is the first thing anyone sees, and
  /// KenBurns magnifies it a further 7% over its first 24 seconds. At
  /// w=1920 it was being drawn across ~2900 device pixels on an ordinary
  /// 1440-wide retina laptop — a 1.5x upscale of an already q=75 JPEG,
  /// then magnified again on top of that. That is where "blurry" came
  /// from; the source photograph is sharp.
  ///
  /// `auto=format` means real browsers get AVIF, so the extra resolution
  /// costs far less than the JPEG figures suggest — measured against the
  /// CDN with a Chrome Accept header, 199 KB at w=1920 against 331 KB at
  /// w=2560. 130 KB is a fair price for the one image the whole page is
  /// judged on, and it is the only image that gets it.
  static const _hero = '?auto=format&fit=crop&w=2560&q=80';

  /// Masjid an-Nabawi, golden hour.
  ///
  /// The card-and-banner sizing. Six other places use this photo at
  /// ordinary sizes — sample packages, the marketplace rows, the Umrah
  /// customizer — and none of them wants a 2560px download.
  static const heroNabawi = '$_base/photo-1591604129939-f1efa4d9f7fa$_wide';

  /// The same photograph at hero resolution. Homepage `_Hero` only.
  static const heroNabawiFullBleed =
      '$_base/photo-1591604129939-f1efa4d9f7fa$_hero';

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

  // ── Guide photography ───────────────────────────────────────────────
  // Same rule as the destination set: downloaded and viewed before
  // being committed. Three guides — health and vaccinations, the
  // Haramain train, and carrying Zamzam home — are deliberately left
  // without one. Nothing in a stock library depicts them honestly, and
  // an arbitrary mosque photo on a vaccination guide is decoration
  // pretending to be information.
  static const haramAerial =
      '$_base/photo-1592326871020-04f58c1a52f3$_card';
  static const nabawiDome =
      '$_base/photo-1667456416191-43ba057635c1$_card';
  static const tawafNight =
      '$_base/photo-1513072064285-240f87fa81e8$_card';
  // Ramadan installment offer page (2026-11-18) — the vetted Unsplash
  // hero ID, at the size the page actually needs. The hero renders at
  // most ~1440 CSS px wide, so 2560 was oversized: it is now the
  // site's standard banner size (w=1920 q=75 — 1.83 MB JPEG vs 2.99 MB
  // at w=2560, −39%), which also covers DPR 1.33 fully; the navy scrim
  // over it hides any softness at DPR 2. NOTE (corrected 2026-11-23):
  // the photo is a NIGHT shot — starry sky above the floodlit Mataaf.
  // The §11 note calling it "daytime" was wrong; the hero's visible
  // band is the floodlit Mataaf, which reads bright. The alt text
  // says only what is visible (Tawaf around the Kaaba), so it stands.
  // §12: the Pehla Ashra band photo (ramadanHaramWide, w=1600) is gone
  // — the date strip carries no image, so the constant and the
  // `_wide1600` suffix were deleted with it.
  static const ramadanHero = '$_base/photo-1513072064285-240f87fa81e8$_wide';
  // ── Ramadan offer package-card headers (S1, 2026-11-23) ─────────────
  // Same two licensed photos as the hero, cropped to a 1000x520 card
  // header. The Tawaf photo is a PORTRAIT night shot (starry sky on
  // top, floodlit Mataaf below) — the §11 note calling it "daytime" is
  // wrong; the hero's visible band is the floodlit Mataaf, which is
  // why it reads bright. Without an explicit height the focalpoint
  // params are ignored (verified 2026-11-23: fp-y 0.2 vs 0.8 returned
  // byte-identical images), and fp-y 0.2 is unusable (sky + cranes).
  // fp-y 0.5 is the Kaaba with Tawaf crowds; fp-y 0.8 is the crowd.
  // All three crops were downloaded and viewed before being committed.
  static const _cardCrop = '?auto=format&fit=crop&w=1000&h=520&q=70';
  static const ramadanCardHaram =
      '$_base/photo-1592326871020-04f58c1a52f3$_cardCrop';
  static const ramadanCardTawafKaaba =
      '$_base/photo-1513072064285-240f87fa81e8$_cardCrop'
      '&crop=focalpoint&fp-x=0.5&fp-y=0.5';
  static const ramadanCardTawafCrowd =
      '$_base/photo-1513072064285-240f87fa81e8$_cardCrop'
      '&crop=focalpoint&fp-x=0.5&fp-y=0.8';
  static const ihramPilgrims =
      '$_base/photo-1782798559003-de508cf19252$_card';
  static const quranReading =
      '$_base/photo-1574545640323-59dc7a2b4a6d$_card';
  static const airportTerminal =
      '$_base/photo-1758531491352-7887c1fe45b3$_card';
  static const packedSuitcase =
      '$_base/photo-1502301197179-65228ab57f78$_card';
  static const passportStamps =
      '$_base/photo-1581553673739-c4906b5d0de8$_card';
  static const phoneMap = '$_base/photo-1604357209793-fca5dca89f97$_card';
  static const banknotes =
      '$_base/photo-1580519542036-c47de6196ba5$_card';
}
