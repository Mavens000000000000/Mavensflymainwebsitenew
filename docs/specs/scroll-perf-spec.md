# MavensFly Home Page — Ordered Scroll-Smoothness Fix List
(Flutter 3.44 web CanvasKit; all fixes are visually invisible — no redesign. Verified against source.)

## Tier 1 — do first (minutes of work, largest wins)

**1. Gate `Parallax` behind the motion kill-switch (P0, ~5 lines)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/parallax.dart`
Change: mirror the `KenBurns`/`ScrollDrift` pattern — add `static const _inert = !AppMotion.ambient;` to `_ParallaxState`; in `initState` (line 38) early-return before `addPostFrameCallback` when `_inert`; at the top of `build` (line 72) add `if (_inert || AppMotion.reduced(context)) return widget.child;`. If parallax is ever re-enabled, additionally wrap `widget.child` (line 79) in `RepaintBoundary`.
Why: lines 46–62 attach a scroll listener that does a `localToGlobal` ancestor walk + `setState` effectively every scroll frame, repainting the 1920px StatsBand photo at 1.16x overscale — and (via fix 2's problem) dirtying the whole viewport layer. `Parallax` is the only motion primitive that reads neither `AppMotion.ambient` nor `AppMotion.reduced`.
Impact: removes the single worst per-frame CPU+raster cost; also tree-shakes dead code.

**2. One-line paint isolation for every staged section (P0, 1 line)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/build_when_near.dart` line 71
Change: `if (released >= stage) return child;` → `if (released >= stage) return RepaintBoundary(child: child);`
Why: the page is `SingleChildScrollView > Column` (app_shell.dart:134-137) with RenderViewport as the nearest boundary, so any repaint anywhere re-records paint for all ~28 sections — including every 4-layer Gaussian `BoxShadow` (`AppShadows.rest`, tokens.dart:159-173, blurs 2/8/20/44 on every card). With boundaries, each section rasters once and is merely translated during scroll; CanvasKit's static-content scroll optimization can finally engage.
Impact: converts dozens of per-frame Gaussian blurs into cached textures — the largest raster win on the page, zero visual change.

**3. Wrap the ~10 above-the-fold (non-staged) sections in `RepaintBoundary` (P0)**
File: `/home/user/Mavensflymainwebsitenew/lib/features/home/home_screen.dart` lines 51–121
Change: wrap each of OffersStrip, `_Hero`, DestinationMarquee, BookDirectRail, StatsBand, PlanByIntentGrid, the featured/AutoSheen block, MarketplaceSection, SaudiaPromoStrip, FlightSearchPanel in `RepaintBoundary(...)`. For the hero specifically, put one `RepaintBoundary` around the `_Hero` root Container (line 210), OUTSIDE the ScrollDrift wrappers — its two full-viewport gradient scrims (249–281), DriftingGlows (333–354) and text collapse into one cached texture, and the nested RBs (photo, CinematicGrade, GeometricPattern) fold into it.
Impact: completes fix 2 for the hottest region (first viewport). Do NOT blanket-wrap smaller widgets — section granularity only.

**4. `SmartImage`: decode at display size via `cacheWidth` (P0)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/smart_image.dart` lines 36–53
Change: wrap the `Stack` body in a `LayoutBuilder` and pass to `Image.network`:
```dart
cacheWidth: constraints.maxWidth.isFinite
    ? (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context)).round()
    : null,
```
(or add an optional `cacheWidth` param and set it at the ~6 card-sized call sites: package_card.dart:104, home_sections.dart:1314, marketplace_section.dart:886, discovery_sections.dart:346; skip the w=2560 full-bleed hero, already right-sized).
Why: w=1000/1920 sources back ~20 surfaces rendered at ~350px; full-res decode lands mid-scroll and blocks the raster thread, and each bitmap holds 4–16x needed GPU texture memory (mobile eviction/re-decode churn).
Impact: eliminates mid-scroll decode spikes and most texture memory; biggest mobile win after fixes 1–3.

## Tier 2 — same day (small, targeted)

**5. `Marquee`: stop listening to the ScrollPosition when motion is reduced (P1)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/marquee.dart` lines 155–197
Change: check reduced-motion BEFORE constructing the AnimatedBuilder — in `build()`: `if (AppMotion.reduced(context)) return SizedBox(height: widget.height, child: ClipRect(child: OverflowBox(maxWidth: double.infinity, alignment: Alignment.centerLeft, child: _row(key: _contentKey))));` — or minimally `animation: AppMotion.reduced(context) ? _controller : Listenable.merge([_controller, _position])`.
Why: with `AppMotion.ambient=false` the builder currently rebuilds a byte-identical Row of 20 stateful InkWell links on every scroll pixel, directly under the hero (hottest path). The RB at line 149 contains repaint but not rebuild/layout.
Impact: removes constant UI-thread rebuild work during initial scrolling.

**6. Trim `AppShadows.rest` from 4 layers to 2 (P1)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/design/tokens.dart` lines 159–173
Change: drop the blur-2 contact layer and blur-44 ambient layer from `.rest` (keep blurs 8/20); consider capping `.hover`'s blur-64 layer similarly. Applied via HoverLift (hover_lift.dart:107) to every card.
Why: at grid-card size the dropped layers are invisible; halves remaining blur cost wherever sections DO legitimately repaint (entrances, hover, resize). Also aligns with shader-warmup guidance: fewer distinct effect combos = fewer first-scroll shader-compile hitches.
Impact: moderate raster savings + fewer one-time stutters; imperceptible visually.

**7. `AutoSheen`: go fully inert under the kill-switch (P2)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/motion_effects.dart` lines 283–345
Change: `static const _inert = !AppMotion.ambient;`; skip creating the `Timer.periodic(7s)` (line 290) and controller when inert; in `build`: `if (_inert) return widget.child;`.
Why: the timer wakes the isolate forever though the sweep can never play, and each child (home_screen.dart:87–98, lead PackageCard) carries a dead Stack + Positioned.fill + AnimatedBuilder.
Impact: small steady-state CPU + smaller web bundle (tree-shaken const).

**8. Reading-progress bar: isolate and quantize (P2)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/app_shell.dart` lines 154–193
Change: wrap the bar's Positioned child in `RepaintBoundary`, and quantize progress to ~0.5% steps before building (early-return identical values) — or replace with a `CustomPaint` whose painter listens to the controller directly (repaint without widget rebuild).
Impact: removes per-pixel rebuild+relayout of the FractionallySizedBox gradient on the hot path.

**9. `CursorSpotlight` static branch + mobile lattice overdraw (P2)**
Files: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/depth_3d.dart` lines 443–466; dark bands at home_screen.dart:666–682, 945–971; home_sections.dart:478, 1419, 1837
Change: in CursorSpotlight's touch/reduced branch, either wrap the radial-gradient overlay in `RepaintBoundary` or skip it entirely when `!AppMotion.ambient` (tracking is its whole point); on mobile, drop `GeometricPattern` from bands that also carry `CinematicGrade` (opacity 0.04 under the grade is invisible on a phone but still a full-band texture to alpha-blend).
Impact: cuts 1–2 band-sized composited textures per visible dark band — GPU fill-rate relief on low-end mobile.

**10. `InstallAppButton`: stop the 3-second forever-poll (P2)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/install_app_button.dart` line 32
Change: replace `Timer.periodic(3s)` with a `beforeinstallprompt` JS event listener, or cancel the timer after ~10 checks.
Impact: minor; removes a recurring rebuild that (pre fixes 2–3) dirtied surrounding paint.

## Tier 3 — deployment/build (no widget code)

**11. Ship `flutter build web --wasm` (Skwasm) (P1)**
Change: build with `--wasm` (JS+CanvasKit fallback is auto-generated). Verify no `dart:html`-only interop packages first. Defer the multithreaded (COOP/COEP `crossOriginIsolated`) tier — `require-corp` breaks cross-origin embeds and Google/Firebase OAuth popups, and had a Chrome 146 blank-screen regression (flutter/flutter#184843); single-threaded Skwasm alone reports ~40% faster scrolling.
Impact: moderate-to-high on CPU-bound jank (build/layout/listeners); lower on raster-bound jank.

**12. Asset/server hygiene (P2)**
Changes: (a) serve card images pre-resized as WebP from the CDN — fix 4's `cacheWidth` cuts decode/GPU cost but not network bytes; (b) brotli + long-lived immutable cache headers on `canvaskit.wasm`/`skwasm.wasm`; keep `canvasKitVariant: auto`; (c) preload the site's .woff2 fonts so glyph-atlas building doesn't hitch the first text-heavy scroll; (d) `precacheImage()` in the home screen's `didChangeDependencies` for the hero + first-two-sections images.

## Tier 4 — structural (larger effort, do only if profiling still shows jank)

**13. Convert the home scroller to `CustomScrollView` slivers (P1 effort-heavy)**
File: `/home/user/Mavensflymainwebsitenew/lib/core/widgets/app_shell.dart` lines 134–137 (+ home_screen.dart:49–191)
Change: replace `SingleChildScrollView(child: Column(...))` with `CustomScrollView(cacheExtent: 1000, slivers: [one SliverToBoxAdapter per section..., SliverToBoxAdapter(child: AppFooter())])`. Keeps StagedSection semantics; no `shrinkWrap` anywhere.
Why: a plain Column has no viewport culling — paint for the entire ~20k-px column is re-recorded whenever the shared layer dirties, and all layout is eager. Slivers give offscreen paint-culling and lazy build/decode with `cacheExtent` headroom.
Impact: large on low-end devices; fixes 2–3 capture most of it cheaply first, which is why this is last.

**14. Optional: clamp effective DPR to 2 on high-DPI screens (P2, test visually)**
Change: MediaQuery/view-configuration override on the landing route capping devicePixelRatio at 2.
Impact: up to ~2.25x fewer rastered pixels on DPR-3 mobile; near-lossless for marketing content, but eyeball text sharpness before shipping.

## Verify after each tier
Profile builds only (`flutter run -d chrome --profile`). With `debugRepaintRainbowEnabled = true`, static sections must NOT cycle colors while scrolling (proves fixes 1–3). Use Chrome DevTools Performance panel to classify remaining jank: main-thread-bound → fixes 4, 5, 11, 13; GPU-bound → fixes 6, 9, 14.