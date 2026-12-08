import 'package:flutter/material.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// MavensFly Design Tokens
///
/// The single source of truth for color, space, radius, elevation and motion.
/// UI code must consume these tokens — never raw hex values or magic numbers.
/// ─────────────────────────────────────────────────────────────────────────

/// Color system: deep "ink" navy (authority, devotion), champagne gold
/// (luxury, warmth) and warm ivory neutrals (calm, editorial).
///
/// BRAND-LOCKED (owner directive, 2026-07-03): ink800 (#102748) and
/// ink500 (#004577) are sampled from the official logo and match the
/// original mavensflytravel.com gradient exactly. Do not change these —
/// or the fonts in typography.dart — without the owner's approval.
abstract final class AppColors {
  // Ink — primary brand scale (anchored on the logo's exact colors)
  static const ink950 = Color(0xFF05101F);
  static const ink900 = Color(0xFF0A1B33);
  static const ink800 = Color(0xFF102748); // logo navy — exact
  static const ink700 = Color(0xFF0C325B);
  static const ink600 = Color(0xFF063C69);
  static const ink500 = Color(0xFF004577); // logo gradient blue — exact
  static const ink400 = Color(0xFF2E6B9C);
  static const ink300 = Color(0xFF6D94BA);
  static const ink200 = Color(0xFFA8BFD8);
  static const ink100 = Color(0xFFD6E1EE);
  static const ink50 = Color(0xFFE9F0F9);

  // Accent scale — ICE BLUE (owner directive 2026-07-07: no yellow/gold
  // fonts; premium white + deep blue + navy). Token names kept as gold*
  // for compatibility across the codebase. Third contrast pass (owner:
  // "sharp colours in dim sections") — the whole scale is saturated so
  // eyebrows, stars, icons and accents cut instead of whispering.
  static const gold700 = Color(0xFF0052A6);
  static const gold600 = Color(0xFF0063BE);
  static const gold500 = Color(0xFF0E7BDA);
  static const gold400 = Color(0xFF3D99EC);
  static const gold300 = Color(0xFF7FBFF6);
  static const gold200 = Color(0xFFBFDFFA);
  static const gold100 = Color(0xFFE8F2FC);

  // Cool light neutrals — matched to mavensflytravel.com's light sections
  // (#F2F6FC family) for brand continuity. Hairlines and fills carry a
  // firmer blue so frames read crisp, never washed-out gray.
  // 2026-12-08 (owner brief): a neutral canvas, F7F9FC, in place of
  // the bluer F2F6FC. 80% of every screen is this and white.
  static const paper = Color(0xFFF7F9FC); // page background
  static const surface = Colors.white; // cards
  static const mist = Color(0xFFE9EEF5); // subtle fills (owner neutral)
  // A hairline, not an outline: DDE3EC reads as an edge without
  // drawing a blue box around every card (was C9D7E9).
  static const line = Color(0xFFDDE3EC); // hairlines
  static const lineOnDark = Color(0x2EFFFFFF);

  /// The frame colour for DENSE, DATA-BEARING surfaces — the console's
  /// cards, table hairlines, input borders and dividers.
  ///
  /// `line` measures 1.46:1 on white. WCAG 1.4.11 asks 3:1 of a boundary
  /// a reader has to make out, and on a marketing page a hairline is
  /// decoration that may whisper — but on a table of forty rows the
  /// border IS the structure, and at 1.46 the console reads flat and
  /// washed out however good the type is. (`line`'s own comment calls it
  /// "crisp, visibly blue". It is neither.)
  ///
  /// Deliberately a SECOND token rather than a change to `line`: the
  /// public site keeps the airy hairline it was designed with, and the
  /// console gets a frame you can see. Same hue and family as ink300 —
  /// two percent darker, which is invisible to the eye and the
  /// difference between 2.94:1 and 3.05:1 on the console's own paper
  /// ground, where a divider on the page (not inside a card) sits.
  // Neutral slate, not blue: 3.42 on white, 3.24 on paper (F7F9FC).
  static const lineStrong = Color(0xFF7C8CA3);

  // Text — tuned darker/brighter for stronger contrast. (Second pass,
  // owner feedback: light sections read "dim" — body and muted text
  // deepened again for crisp readability on every band.)
  static const textPrimary = Color(0xFF102748); // logo navy — exact
  static const textSecondary = Color(0xFF2E425C);
  // #44607F measured 4.02:1 against the deepest part of the paper grade
  // — under the 4.5:1 that body-size text needs. The grade is what moved:
  // the light ground used to be one flat #F2F6FC and now falls to
  // #BACDE6 at the far corner, and nothing re-checked the palette against
  // the new floor. Four percent darker on the same hue clears it at
  // 4.53:1 and reads no heavier. tool/build/check_contrast.mjs holds the
  // line from here.
  // Unchanged on 2026-12-08: the owner's muted 6B778C measures 4.29 on
  // the new paper and far less on the marketing grade this token is
  // also checked against, so the muted text keeps its AA-safe value.
  static const textTertiary = Color(0xFF3F5875);
  static const textOnDark = Colors.white;
  static const textOnDarkMuted = Color(0xE8FFFFFF);
  // 80% white (was 75%, BF): on a glass tile under the console band's
  // corner light the 75% measured 4.6:1, a pass by a tenth. See
  // heroGradient below for the figures.
  static const textOnDarkFaint = Color(0xCCFFFFFF);

  // Functional
  static const whatsapp = Color(0xFF1FAD53);
  // #1E8E5A measured 4.14:1 on white — under the 4.5:1 body text needs,
  // and 3.72:1 on its own 9% tint, which is where it is actually used and
  // where the type is 8.5px. The result was that WON, PAID and CONFIRMED
  // read WEAKER than LOST, which is precisely backwards. Darkened on the
  // same hue: 5.34:1 on white, 4.73:1 on the tint, and it reads no
  // heavier — the same correction, for the same reason, that
  // textTertiary already carries above.
  // tool/build/check_contrast.mjs holds the line from here.
  static const success = Color(0xFF1A7A4C);
  static const error = Color(0xFFB3442E);

  /// The two states the palette had no colour for, so every screen that
  /// needed one reached for a raw literal or reused `error` — which told
  /// an operator that "awaiting approval" and "the save failed" were the
  /// same kind of event.
  static const warning = Color(0xFF8A5A00); // 5.93:1 on white
  static const info = gold700; // 7.62:1 on white — already in the scale

  // ── Console navigation rail ─────────────────────────────────────────
  //
  // The four colours that define the sidebar were raw Color(0x…) literals
  // in admin_dashboard.dart with no token behind them, and three of the
  // four were the ones failing contrast. They are tokens now, at ratios
  // that pass, measured against the rail's own gradient.
  //
  // The rail paints inkGradient (ink950 → ink800 → ink500), so the LOWER
  // group headers sit on the lightest end — which is the end that has to
  // clear the bar. Every ratio below is stated against ink500, the worst
  // case, not against the navy at the top.

  /// Group headers ("OPERATIONS", "ACCOUNTING"). Was #6E8FB5 = 2.96:1 on
  /// ink500 — failing both AA and AA-large, on 10px uppercase type.
  static const navGroup = ink200; // 5.25:1 on ink500

  /// Unselected item labels. Was #C9D9EC.
  static const navItem = Color(0xFFDCE8F5); // 7.85:1 on ink500

  /// Icons and secondary marks on the rail. Was #9DB6D4.
  static const navIcon = Color(0xFFB9CFE6); // 6.14:1 on ink500

  /// The selected item's fill. Was `goldGradient`, whose lightest stop is
  /// gold400 (#3D99EC) — white on it measures 3.01:1, on the most-clicked
  /// control in the console, at 12.5px w700, which is not "large text" by
  /// any reading of 1.4.3.
  ///
  /// Same gradient, same direction, one stop darker at the light end: the
  /// selection still reads as the brand's blue sweep and the label on it
  /// is legible.
  static const navSelected = gold600; // white on it: 5.95:1
  static const navSelectedGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gold600, gold700, ink500],
  );

  /// Signature dark gradient — the logo's own navy→blue, exactly as on
  /// the original mavensflytravel.com (#102748 → #004577).
  static const inkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [ink950, ink800, ink500],
    stops: [0.0, 0.5, 1.0],
  );

  /// ── THE CONSOLE'S ONE BRAND SURFACE ─────────────────────────────────
  ///
  /// Owner brief, 8 Dec 2026: white and neutral for most of the screen,
  /// the brand navy for about a sixth of it, never a screen that is navy
  /// all over. So the staff console spends its navy in ONE place per
  /// screen: the band at the top of the entrance and of each
  /// department's dashboard (widgets/console_hero.dart). These are that
  /// band's colours. Fixed, not `cc`: the band is navy in both
  /// brightnesses.
  ///
  /// It runs from a near-black navy to the logo blue. Type on it is
  /// measured twice. Against the flat logo blue (#004577), the
  /// gradient's light end: white 9.9:1, textOnDarkMuted 8.5:1,
  /// textOnDarkFaint 6.9:1, heroAccent 5.0:1. And at the band's real
  /// lightest point, which is NOT the flat blue: the top right corner,
  /// where the corner light (heroLight) lies over the blue, on a
  /// figure tile (heroTile). There, on the finance band at a 1440 px
  /// window: white 6.8:1, textOnDarkMuted 6.0:1, textOnDarkFaint
  /// 5.0:1, heroAccent 3.5:1.
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0A1A33), ink800, ink500],
    stops: [0.0, 0.52, 1.0],
  );

  /// The one coloured word on the band (a first name, an eyebrow).
  /// For the band's left half only, where it measures at least 4.9:1
  /// with or without a tile under it. Under the corner light at the
  /// right it falls to 3.5:1 on a tile, too little for small text.
  static const heroAccent = gold300;

  /// A figure tile on the band: a pane of slightly lighter glass with a
  /// hairline, so four numbers read as four things without four boxes
  /// of a different colour.
  static const heroTile = Color(0x14FFFFFF);
  static const heroTileLine = Color(0x29FFFFFF);

  /// The band's only ornament: a soft light in its far corner (this
  /// blue, fading to nothing) and three hairline rings.
  static const heroLight = Color(0x383D99EC);
  static const heroLightEdge = Color(0x003D99EC);
  static const heroRing = Color(0x17FFFFFF);

  /// Bright-blue gradient for premium CTAs.
  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gold400, gold500, ink500],
  );

  /// Ground for light full-bleed bands — a deliberate, visible cool-blue
  /// wash (never a faint gray) so alternating sections read as framed,
  /// saturated surfaces against the white page.
  static const bandGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFE6EFFA), Color(0xFFD7E5F5)],
  );
}

/// 4-pt spacing scale.
abstract final class AppSpace {
  // The gaps that were missing, and that the console therefore wrote by
  // hand 74 times: `AppSpace.sm + 2` appearing throughout a codebase is
  // the scale telling you it has no step there.
  static const xxs = 2.0;
  static const xs = 4.0;
  static const xs2 = 6.0;
  static const sm = 8.0;
  static const sm2 = 10.0;
  static const smd = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;

  // ── Console rhythm (layout restructure S-9) ─────────────────────────
  //
  // Semantic aliases for the console's stepped spacing, so screens name
  // the ROLE of a gap instead of reaching for the same 16 everywhere:
  // page padding 24, section gap 32, panel padding 24, control gap 12,
  // row gap 8. Values alias the scale above — one source of truth, no
  // second scale to drift. (`section` below stays the marketing
  // rhythm at 64; the console's section gap is [sectionGap].)
  static const page = lg; // 24 — page padding
  static const sectionGap = xl; // 32 — gap between console sections
  static const panel = lg; // 24 — panel/card padding
  static const control = smd; // 12 — gap between controls
  static const row = sm; // 8 — gap between rows
  /// Vertical rhythm between page sections.
  ///
  /// Was 88/56. At 88 every gap on the page was identical and large
  /// enough that sections read as separate sheets floating apart rather
  /// than as one document — roughly 200px of nothing between a band and
  /// the next headline once each section's own padding was added on top.
  /// Tightened so the page holds together; full-bleed bands still carry
  /// their own generous internal padding, which is where the breathing
  /// room belongs.
  static const section = 64.0;
  static const sectionMobile = 44.0;
}

/// Corner radii, aligned to mavensflytravel.com's own language.
///
/// The reference export's stylesheet is emphatic about roundness — its
/// most-used radii are 40px (×10), 60px (×9), 50px (×6), 28px (×6) and
/// 24px (×6). This scale topped out at 28 and sat mostly at 14, which is
/// the default-ish radius every framework ships and reads as neither
/// sharp nor soft: it is the radius of not having decided. Moved up a
/// step throughout so cards, panels and bands carry the brand's actual
/// softness, with a new `xxl` for the large full-bleed surfaces the
/// reference rounds hardest.
abstract final class AppRadius {
  /// Dense controls — a pill, a chip, a tight inset field. The scale
  /// bottomed out at 12, so the console reached past it for `circular(8)`
  /// and `circular(6)` instead.
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 40.0;
  static const pill = 999.0;
}

/// Layered soft shadows — never use Material elevation defaults.
///
/// Tinted on #004577, the logo's own gradient blue, exactly as the
/// reference site does (`rgba(0,69,119,0.1)` … `rgba(0,69,119,0.25)`).
/// These were previously cast in #0B2545 — a colour that appears nowhere
/// in the brand — which is why cards read as sitting on grey paper
/// instead of on the blue ground actually behind them. A shadow is the
/// ground seen through the object; it has to be the ground's colour.
/// Two layers were also too few. A real shadow is not one blur — it is
/// the contact edge, the near falloff and the far ambient occlusion, and
/// stacking three or four with rising blur and falling alpha is what
/// makes an object look like it is ON something rather than like it has a
/// grey rectangle behind it. Measured against the regraded ground, cards
/// at the old 8% over 24px did not separate at all; the reference site
/// runs a single `0 8px 20px rgba(0,69,119,0.25)`, which is three times
/// the alpha in one layer. This is that weight, spread across the falloff
/// so it stays soft.
/// PERF: trimmed from four Gaussian layers to two. At grid-card size the
/// blur-2 contact edge and blur-44 ambient wash are invisible — measured
/// against each other in screenshots they do not read — but every layer
/// is a separate Gaussian pass wherever a card legitimately repaints
/// (entrances, hover, resize), and fewer distinct effect combos also
/// means fewer first-scroll shader-compile hitches. The two kept layers
/// carry the falloff weight the note above argues for.
/// The CONSOLE's dark palette.
///
/// ── WHY THIS IS A SEPARATE CLASS AND NOT A CHANGED ONE ─────────────────
///
/// The light tokens are brand-locked: ink800 and ink500 are sampled from
/// the logo, and the July directive fixed the accent scale. Nothing here
/// touches them. Dark mode is a set of NEW semantic slots the console
/// resolves at paint time; the public site and the campaign pages keep
/// the locked light palette exactly as they are, which is also the right
/// answer for a marketing page.
///
/// ── HOW THE VALUES WERE CHOSEN ─────────────────────────────────────────
///
/// Not by eye. Every pair below was computed against WCAG before it was
/// written down, and `check_contrast.mjs` now re-computes all of them on
/// every build — so this palette ships proven rather than plausible, the
/// same way the light one does.
///
/// The grounds are navy-tinted rather than neutral grey, because the
/// brand is a navy and a dark console in neutral grey reads as somebody
/// else's product. They are also not black: pure black with light text
/// is the highest contrast available and the most tiring to read for
/// eight hours, which is how long this screen is open.
///
/// The accent is a LIGHTER blue than the light theme's. #0052A6 is a
/// 4.7:1 foreground on white and a 2.1:1 foreground on a dark card —
/// the same token cannot serve both, and the one that has to change is
/// the one nobody sampled from a logo.
abstract final class ConsoleDark {
  /// Page ground.
  static const paper = Color(0xFF0A1420);

  /// Cards, tables, dialogs — what sits on the page.
  static const surface = Color(0xFF121F30);

  /// Subtle fills: a table header, a selected row, a chip.
  static const mist = Color(0xFF1A2A3D);

  /// Hairlines that are decoration.
  static const line = Color(0xFF24374D);

  /// Hairlines that are STRUCTURE — a table's borders, an input's edge.
  /// WCAG 1.4.11 asks 3:1 of these, and this clears it on every dark
  /// ground including `mist`, the lightest one it is ever drawn on.
  static const lineStrong = Color(0xFF6D8FBB);

  static const textPrimary = Color(0xFFE8EFF7);
  static const textSecondary = Color(0xFFB4C6DA);
  static const textTertiary = Color(0xFF8FA6BF);

  /// The interactive accent — links, focus, the selected nav item.
  static const accent = Color(0xFF6FB4F2);
  static const accentStrong = Color(0xFF93CBF8);

  /// Status. Lightened from the light theme's for the same reason the
  /// accent is: #1A7A4C on a dark card is 2.3:1.
  static const success = Color(0xFF5FD39B);
  static const error = Color(0xFFFF9483);
  static const warning = Color(0xFFE9B44C);
  static const info = Color(0xFF93CBF8);

  // ── THE TWO RAMPS, INVERTED ─────────────────────────────────────────
  //
  // The console does not only paint from the semantic slots above. It
  // reaches into `AppColors`' two scales 400 times: the ink ramp for
  // headings, figures and icons, the gold ramp for accents and tinted
  // fills. Mapping all of them onto four semantic slots would have
  // flattened a design that deliberately has depth — every heading the
  // same weight as every label — so both scales are carried across
  // whole, under the SAME NAMES, and inverted.
  //
  // Inverted is the right word and not a euphemism for "reversed by
  // hand": in the light console a HIGH number is dark (ink800 is the
  // heading navy) and a LOW number is light (ink50 is a tinted fill).
  // Both facts hold in the dark console with the polarity flipped, so
  // ink800 is still the heading colour and ink50 is still the faintest
  // fill — the call sites keep meaning what they meant, which is the
  // only reason a mechanical sweep of 865 references is safe.
  //
  // Anchored, not interpolated: ink800 IS textPrimary here exactly as
  // #102748 IS textPrimary in the light palette, and ink500 — the logo
  // blue, the console's "this is a link/figure that matters" colour —
  // lands on accentStrong.

  static const ink950 = Color(0xFFF2F7FC);
  static const ink900 = Color(0xFFEDF3FA);
  static const ink800 = textPrimary; // heading navy ⇄ heading white
  static const ink700 = Color(0xFFCBDEF3);
  static const ink600 = Color(0xFFB1D0EE);
  static const ink500 = accentStrong; // logo blue ⇄ bright blue
  static const ink400 = accent;
  static const ink300 = Color(0xFF4E8FC9);
  static const ink200 = Color(0xFF3A5F85);
  static const ink100 = Color(0xFF1E3550);
  static const ink50 = Color(0xFF17293E);

  static const gold700 = Color(0xFF93CBF8);
  static const gold600 = Color(0xFF6FB4F2);
  static const gold500 = Color(0xFF5FA6E8);
  static const gold400 = Color(0xFF4A90D6);
  static const gold300 = Color(0xFF2E67A2);
  static const gold200 = Color(0xFF204B78);
  static const gold100 = Color(0xFF16314D);
}

abstract final class AppShadows {
  /// ── AN ELEVATION SCALE, BECAUSE TWO SHADOWS ARE NOT A SYSTEM ────────
  ///
  /// This class held exactly `rest`, `hover` and a glow — a marketing
  /// card at rest and the same card under a cursor. Everything else in
  /// the product that needed to sit above its background either reused
  /// `rest` (far too heavy for a data table: two shadows, 20px blur,
  /// 8px down) or invented a hex inline. The console's own table did
  /// exactly that, and an inline `Color(0x0A0B1B2B)` is a token that
  /// exists without a name.
  ///
  /// Three tiers, and the tier is chosen by WHAT THE THING IS rather
  /// than by how it should look:
  ///
  ///   e1 — attached. A table, a panel, a card in a grid. It sits ON the
  ///        page and the shadow only separates it from the wash.
  ///   e2 — lifted. A menu, a popover, a sticky bar. Above the page but
  ///        still part of it.
  ///   e3 — over. A dialog. Something the page cannot be used behind.
  ///
  /// Blur grows faster than offset on purpose: a large offset with a
  /// tight blur reads as a drop shadow from a 2010 UI kit, and the thing
  /// that makes elevation feel expensive is a wide, faint penumbra.
  ///
  /// All four are the ink hue, never neutral black. A grey shadow on a
  /// blue-tinted page (`paper` is #F2F6FC) goes muddy; tinting it with
  /// the brand navy keeps the whole surface one temperature.
  ///
  /// CONSOLE ROLE ASSIGNMENT (layout restructure S-1): the page itself
  /// is flat paper (no shadow); resting panels, tables and KPI tiles
  /// take e1; sticky bars, summaries and the top bar take e2; dialogs
  /// and overlays take e3. `rest`/`hover`/`goldGlow` are public-site
  /// marketing shadows — console surfaces must not use them, or every
  /// card floats at the same height and the levels collapse.
  static const e1 = [
    BoxShadow(color: Color(0x0F004577), blurRadius: 10, offset: Offset(0, 2)),
  ];

  static const e2 = [
    BoxShadow(color: Color(0x14004577), blurRadius: 18, offset: Offset(0, 5)),
    BoxShadow(color: Color(0x0A004577), blurRadius: 4, offset: Offset(0, 1)),
  ];

  static const e3 = [
    BoxShadow(color: Color(0x24004577), blurRadius: 44, offset: Offset(0, 18)),
    BoxShadow(color: Color(0x14004577), blurRadius: 12, offset: Offset(0, 4)),
  ];

  static const rest = [
    BoxShadow(color: Color(0x14004577), blurRadius: 8, offset: Offset(0, 3)),
    BoxShadow(color: Color(0x1F004577), blurRadius: 20, offset: Offset(0, 8)),
  ];

  static const hover = [
    BoxShadow(color: Color(0x24004577), blurRadius: 14, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x38004577), blurRadius: 34, offset: Offset(0, 16)),
  ];

  static const goldGlow = [
    BoxShadow(color: Color(0x331E78C8), blurRadius: 32, offset: Offset(0, 10)),
  ];
}

abstract final class AppMotion {
  /// Ambient motion, site-wide. Currently OFF.
  ///
  /// Owner directive: "remove all animations from landing page and remove
  /// any lag, it seems very loaded".
  ///
  /// This is one `const bool` rather than seventy edits because the
  /// motion in this codebase is not seventy independent decisions — it is
  /// one decision applied in seventy places, and it has to be reversible
  /// as one decision too. Everything downstream already reads
  /// [reduced], because tool/build/check_motion.mjs has required that of
  /// every looping animation since the reduced-motion work; this simply
  /// makes that path the default for everybody instead of only for
  /// visitors whose OS asks for it.
  ///
  /// Being a compile-time constant matters twice over. The ternaries
  /// below stay `const`, so nothing that was a const widget stops being
  /// one; and the dead branch is tree-shaken, so the animation code that
  /// is now unreachable does not ship.
  ///
  /// Set to `true` to bring the motion back, all of it, in one place.
  static const bool ambient = false;

  /// Interface feedback — the console's side of the same decision.
  ///
  /// [ambient] answers "should the MARKETING SITE move?", and the owner's
  /// answer was no: drifting gradients and parallax on a landing page
  /// read as lag on a Lahore mobile. But it is a global `const`, so it
  /// silently governed the admin console too — every `AppMotion.fast`
  /// there, including the sidebar's selection transition and every button
  /// hover, collapsed to one millisecond.
  ///
  /// Those are not ambient motion. They are FEEDBACK: the 120ms that
  /// tells a person their click landed on the thing they aimed at. A
  /// landing-page decision should not have been making that call, and
  /// this is the boolean that separates them.
  static const bool ui = true;

  // A cut, not a quick transition. "Remove all animations" is not "make
  // the animations fast", so these collapse to less than one frame:
  // hover still lifts a card, focus still draws a ring, a tab still swaps
  // its panel — they simply do it between frames. Feedback survives,
  // choreography does not.
  //
  // One millisecond rather than Duration.zero, and not out of caution —
  // zero genuinely breaks Flutter. AnimatedSize (three call sites here:
  // flight search, marketplace, hotel compare) starts its controller from
  // inside performLayout; at zero the controller completes synchronously
  // and re-dirties the render object it is still laying out, which
  // asserts with "A RenderAnimatedSize was mutated in its own
  // performLayout implementation" and takes the route down with it. At
  // 1ms the completion lands on the next tick instead. Nothing renders in
  // under a frame either way, so this is the same cut with none of the
  // reentrancy.
  static const _cut = Duration(milliseconds: 1);
  static const fast = ambient ? Duration(milliseconds: 160) : _cut;
  static const base = ambient ? Duration(milliseconds: 240) : _cut;
  static const slow = ambient ? Duration(milliseconds: 420) : _cut;
  static const easeOut = Curves.easeOutCubic;

  /// Console feedback durations. Short enough that nobody waits, long
  /// enough that the eye follows what moved.
  ///
  /// Deliberately shorter than the site's — an operator crosses this
  /// interface hundreds of times a day, and 240ms that delights a
  /// first-time visitor is an obstacle by the fortieth click.
  static const uiFast = ui ? Duration(milliseconds: 110) : _cut;
  static const uiBase = ui ? Duration(milliseconds: 160) : _cut;

  /// True when the visitor has asked their system for less movement.
  ///
  /// On the web this is `prefers-reduced-motion: reduce`, which Flutter's
  /// engine watches and surfaces as `MediaQuery.disableAnimations`. It is
  /// not a niche setting: it is what people with vestibular disorders,
  /// migraine triggers and motion sensitivity turn on precisely so that
  /// sites like this one stop moving at them.
  ///
  /// This lives here, on the motion token, because it was previously
  /// re-implemented privately in three separate files — and the three
  /// files that forgot to implement it are the reason this exists. A
  /// motion primitive that cannot see this flag will always eventually be
  /// written, unless there is one obvious place to read it from.
  ///
  /// `maybe` because the 404 route and a few test harnesses build widgets
  /// with no MediaQuery ancestor; absent means "no preference expressed".
  ///
  /// With [ambient] off this is unconditionally true, which is what makes
  /// one constant switch off every looping animation on the site: the
  /// guard has required each of them to route through here for a while
  /// now, so there is no second path to find.
  static bool reduced(BuildContext context) =>
      !ambient || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
}
