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
| Hosting (web) | Firebase Hosting | Fast CDN, free tier, custom domain support |
| i18n | Flutter ARB l10n | English first; Urdu (RTL) and more as add-ons |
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

## Contact constants

WhatsApp +92 325 7359610 · Facebook id=61570379166128 ·
Instagram @mavensflytravelandtours · TikTok @mavensflytravel
