# MavensFly Travel & Tours — website

Umrah packages, international tours and visa assistance from Pakistan.
Tagline: "Where Devotion Meets Destination."

> This README replaces the Flutter boilerplate that used to live here.
> It describes the system as it actually runs. If a step below disagrees
> with the code, the code wins — and the README should be fixed.

## What runs where

| Piece | Where it runs | What it is |
| --- | --- | --- |
| Flutter web app (this repo's `lib/`) | Coolify container → **https://mavensflytravel.com** (canonical site) and Firebase Hosting → https://mavensfly.web.app | The storefront + admin console |
| `server/` (Node/Express) | Coolify, same server as the site | Triggers, crons, PDF vouchers, staff API. **This is the production backend.** |
| Firestore | Firebase project `mavensfly` | The database. The app reads packages, settings and content from here. |
| `functions/` | **Nowhere — superseded, do not deploy** | Old Cloud Functions shell, kept for reference. Deploying it alongside `server/` double-fires every trigger (double WhatsApp, double vendor rows). Guards: `deploy.sh` and `firebase.json` (no functions source); GitHub deploys nothing. See the banner at the top of `functions/index.js`. |
| Prerendered SEO HTML | Built into the site image / Hosting deploy | `tool/seo/prerender.mjs` writes crawlable HTML, canonicals, JSON-LD and the sitemap for ~125 routes after every Flutter build. |

The canonical public site is **mavensflytravel.com (no www)**.
`www.mavensflytravel.com` 301-redirects to it (nginx — see
`docs/404-AND-REDIRECTS.md`). Every canonical tag and the sitemap use
the apex domain.

## Run it locally

```bash
flutter pub get
flutter run -d chrome            # storefront + console, sample data until Firebase connects
```

Firebase is configured in `lib/data/firebase/firebase_bootstrap.dart`.
If the backend cannot be reached at boot, the storefront now says so:
a red banner on every page ("live data unavailable") plus an `MF-ALERT`
line in the console — sample prices are never again shown silently as
if they were live. Booking and inquiry writes refuse to run offline
(they fall back to WhatsApp). See `lib/data/repositories.dart`.

## Checks (run before you push)

```bash
flutter analyze
flutter test --exclude-tags golden
for g in tool/build/check_*.mjs; do node "$g"; done
sh tool/build/smoke_server.sh
```

The same checks run in `.github/workflows/checks.yml`, plus
`check_links` (every internal link points at a real route) and
`check_cache_policy` (the Cache-Control nginx actually emits).
The Dockerfile runs the prerender + `check_meta` + `check_schema`
after the build.

## Deploy

```bash
./deploy.sh            # build web + prerender + guard + deploy hosting & rules
```

`deploy.sh` **fails before any deploy step** if the prerender output
is missing or stale (no sitemap, fewer than 100 route pages, a probed
route without a canonical, or a failing `check_meta`). That guard
exists because this script used to deploy without prerendering at all,
which could ship a shell with no SEO HTML while Coolify kept serving
the older, correct pages.

`./deploy.sh --all` (functions) is **refused by default** — see the
`functions/` row above. The staff console and the API are rebuilt by
Coolify after every push to `main`, so `main` is the live system: read
`AGENTS.md` before you push anything. GitHub only runs the checks
(`.github/workflows/checks.yml`); it deploys nothing.

## Staging, rollback, proposals

- **Staging plan:** `docs/STAGING-PLAN.md` (owned by the Phase A agent;
  not edited here). Until staging exists, every change goes
  straight to production —
  that is the project's biggest operational risk, and the reason the
  deploy guards above are strict.
- **Rollback:** `docs/ROLLBACK-RUNBOOK.md` — Coolify previous-image
  redeploy, Firebase Hosting rollback, verification steps.
- **Proposals (NOT applied, owner decisions needed):**
  `docs/PROPOSALS/` — CORS tightening, booking-tracker lookup change,
  booking attribution. Each file ends with its pending decisions.
- **404 / www redirects:** `docs/404-AND-REDIRECTS.md`.

## Content the owner still owes (nothing invented)

- `TODO(owner)`: real **DTS licence number** — the site no longer
  calls itself "licensed" anywhere (badges, SEO manifest, llms.txt)
  until a verifiable number is supplied. Fill it in
  `lib/core/constants/credentials.dart` and the claim returns in its
  checkable form ("DTS Licence #…"). See `docs/COMPLIANCE.md`.
- `TODO(owner)`: trust-section figures (years in business, customers
  served) — no stats are shown that the business has not confirmed.
- `TODO(owner)`: security contact email — see `SECURITY.md`.

## Contact

- **WhatsApp (travel desk):** +92 325 7359610 — https://wa.me/923257359610
- **Office:** 3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali
  Road, Township, Block 1, Sector B1, Lahore 54770, Pakistan
- **Social:** Facebook, Instagram and TikTok links are in
  `web/index.html` (JSON-LD `sameAs`).
- `TODO(owner)`: add a monitored support email here once one exists —
  none is invented in this README.
