# MavensFly B2C — Architecture Plan

One Flutter codebase serving the customer-facing (B2C) side of MavensFly Travel & Tours:
**website, Android app, iOS app, and Windows desktop app.**
(The B2B agent portal at mavensflyagents.com is a separate, finished project — out of scope.)

## Why this project exists

The current site (mavensflytravel.com) is built on the Zyro/Hostinger site builder, renders
blank content sections, and cannot be maintained as code. This project replaces it with a
codebase the company owns.

## Stack

| Layer | Choice | Reason |
|---|---|---|
| UI | Flutter (stable), Material 3 | One codebase → web + Android + iOS + Windows |
| Routing | go_router | Deep links + clean web URLs (`/umrah-packages`, `/tours/baku`) |
| State | Riverpod | Testable, works identically on all platforms |
| Backend | Firebase (Firestore, Auth, Storage) | Staff edit packages/prices via admin panel, no redeploys |
| Hosting (web) | Docker + `nginx:alpine` on Coolify | Static build served from an image the company owns; see `docs/COOLIFY-DEPLOY.md`. (Was Firebase Hosting; the backend still is.) |
| i18n | Hand-rolled string table (`lib/core/i18n/app_lang.dart`) | 8 languages, ~180 keys. **Not** ARB — there is no `l10n.yaml` and no `.arb` file in the repo. Nav, footer and CTAs are translated; long-form page prose is not, and renders LTR inside RTL locales |
| Currency | PKR base + admin-editable rates | Multi-currency display as add-on |

## Core product decisions (owner, 2026-07-03)

- **Booking**: WhatsApp deep links + inquiry forms **and** full online booking.
- **Payments** (pluggable gateway interface):
  1. Bank transfer + receipt upload — live from day one, verified in admin panel.
  2. PayFast — enabled when merchant account exists.
  3. JazzCash / EasyPaisa — enabled when merchant registration exists.
- **Design**: keep branding — navy blue + white, plane logo, tagline
  *"Where Devotion Meets Destination"* — with a modern UI.
- **Content**: launches with placeholder packages; owner enters real data via admin panel.

## App structure (feature-first)

```
lib/
  main.dart
  core/            # theme, routing, l10n, currency, constants, responsive shell
  data/            # models + Firestore repositories
  features/
    home/
    umrah/         # packages list/detail, visa assistance
    tours/         # Baku, 4-countries, generic tour pages
    visas/
    travel_assistant/
    about/
    booking/       # booking form, payment step, receipt upload
    admin/         # auth-gated CRUD, inquiries, bookings, payment verification
```

## Firestore collections

`packages`, `tours`, `inquiries`, `bookings`, `payments`, `settings`
(content fields stored as localizable maps, e.g. `title: {en: "...", ur: "..."}`).
Public read for content; writes require authenticated admin.

## Known risks / mitigations

- **Flutter web SEO is weak** (canvas rendering). Mitigation: proper meta/OG tags,
  sitemap.xml, robots.txt, and prerendered static landing content for crawlers.
- **iOS build needs a Mac** + $99/yr Apple Developer account — flagged to owner.
- **Old site page map to preserve** (for redirects/SEO continuity): /umrah-packages,
  /umrah-visa-assistance, /baku-tour-azerbaijan-travel, /4-countries-tour,
  /visa-assistancewith-mavensfly, /travel-assistant, /about-mavensfly.
  All are live as `GoRoute` redirects and their targets are checked by
  `tool/build/check_links.mjs`. `/visa-assistancewith-mavensfly` is missing
  a hyphen on purpose — that is the URL the old site published.
- **Test accounts are live on the deployed portal.** Eleven
  `*.test@mavensfly.dev` accounts share one password, and it is written in
  a credentials file since removed (the accounts were deleted 2026-08-12). The repo is private,
  which is not the same as the accounts being safe. Suspend or delete them.
- **No photography.** `Article.image` is absent on 26 guides and
  `Product.image` on 12 packages. `check_schema.mjs` reports this and does
  not fail on it, because the alternative — pointing the schema at stock
  photos of mosques the company has no relationship with — is a false claim
  made to a search engine.
- **Regulatory claims deliberately absent**: no Hajj prices, no HGO licence
  claim, no IATA/PCAA/MoRA numbers or logos, no `geo` coordinates and no
  `openingHours`. Each is missing because it is not verified, not because
  it was forgotten. See `docs/COMPLIANCE.md`.

## Build guards

Nine steps run inside the Docker build, between `flutter build web` and
the nginx stage — eight checks and the precompressor, in the order the
`Dockerfile` runs them. Each check **fails the build**. They are not style checks:
every one of them exists because the fault it catches had already shipped
or was one edit away, and none of them announce themselves in the UI —
that is precisely why they are automated rather than remembered.

| Guard | Fails when | Because |
|---|---|---|
| `tool/build/check_glyphs.mjs` | a character in a Dart string literal is in none of the 10 bundled fonts | a tofu box (□) is a rendering bug that reaches the visitor. The font subset once dropped `≈`, which `PriceText` prints for every non-PKR amount |
| `tool/build/check_contrast.mjs` | any text or icon token falls under WCAG 1.4.3/1.4.11 against any ground the page paints | the paper grade changed what sits *under* the text; two colours had quietly dropped below the floor without looking broken |
| `tool/build/check_motion.mjs` | a file starts a repeating animation without reading `AppMotion.reduced` | three of six animating files ignored `prefers-reduced-motion`, including the scroll-entrance wrapper used in 75 places |
| `tool/build/check_package_consistency.mjs` | a package's price, duration or itinerary differs between the Dart page that renders it and the JS schema Google is told | one tour was indexed at PKR 185,000 against a page selling it for 240,000, and another was advertised as a "4 Countries EUROPE Tour" for a Sri Lanka–Thailand–Indonesia–Malaysia itinerary. Both files were internally consistent, which is why review never caught it. Runs before prerender, so a mismatch is never written into the 125 HTML files |
| `tool/build/check_toolbars.mjs` | a console toolbar pushes its buttons right with a `Spacer` and has no elastic child to absorb a shortfall | those buttons clip off the screen on anything narrower than a desktop, silently — a release build carries no layout assertions. Three were live, including the Files toolbar's "New File" and the control that removes a vendor-branded screenshot before approval can mirror it to a customer |
| `tool/build/check_links.mjs` | an in-app navigation, a crawlable href, or a redirect points at a route that does not exist | go_router hands unmatched paths to `errorBuilder`, so a dead link is a silent 404 — the homepage's "Continue on the Web" button pointed at `/booking` for months |
| `tool/seo/check_meta.mjs` | a title exceeds 60 chars, a description 158, or a route has no inbound link | titles regress in ordinary copy edits; 22 routes were once orphans Google treated as pages nobody cares about |
| `tool/seo/check_schema.mjs` | `aggregateRating`/`review` appears on this company's own business node, or a city page claims the Lahore address | the first is a Google manual-action risk, the second a false local signal — both look like obvious improvements |
| `tool/build/precompress.mjs` | (not a check) writes `.br`/`.gz` beside every compressible asset | nginx serves them via `brotli_static`. Measured on the current bundle, the five files a first visit must have — `index.html`, `flutter_bootstrap.js`, `main.dart.js`, `canvaskit.js`, `canvaskit.wasm` — are 10.3 MB raw and **2.5 MB** brotli'd, of which CanvasKit is 1.6 MB |

Run any of them locally after `flutter build web` and
`node tool/seo/prerender.mjs`:

```sh
node tool/build/check_links.mjs
```

Each has been verified to actually fail by planting the violation it is
meant to catch. A guard that cannot fail is worse than no guard, because
it reads as evidence.

**Two rules are carried by `check_schema.mjs` alone** and would otherwise
live only in prose: no self-serving review markup, and no office address
on a city page where there is no office. If that file is ever deleted,
those decisions go with it.

## Browser audits

The build guards above read source and HTML. Four probes in
`tool/audit/` read *pixels*, driving a real Chromium against a local
build, for the class of fault that has no error message: a focus ring
that never draws, a page that keeps moving under `prefers-reduced-motion`,
a form field that announces nothing, a layout that overflows only at
320px. They are not in the Docker build — a headless run takes minutes
per route and needs a server, and a slow check in the build path gets
deleted rather than fixed.

`tool/audit/README.md` is the important half. It records the measurement
traps that each produced a confident wrong answer first — including the
one that reached production as a fix and had to be reverted, where a
missing-glyph box was an artefact of a sandbox with no route to
`fonts.gstatic.com` rather than anything the site was doing.

## Contact constants

WhatsApp +92 325 7359610 · Facebook id=61570379166128 ·
Instagram @mavensflytravelandtours · TikTok @mavensflytravel
