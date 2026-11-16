# 404s and www → non-www — how they work now (Phase B, 2026-10-25)

## The problem that was fixed

A mistyped or stale URL used to return the **homepage with HTTP 200**:
`firebase.json` rewrote `** → /index.html` and nginx fell everything
through to `/index.html`. Google calls that a soft-404, and it is: the
URL does not exist, but the server claims success. Real pages and fake
pages were indistinguishable to crawlers.

The in-app side was already fixed before this phase: go_router's
`errorBuilder` in `lib/core/routing/app_router.dart` renders the
branded `NotFoundScreen` (nav, footer, links home) instead of the raw
`GoException` text. What was missing was the **HTTP status** — a
Flutter app cannot set it, because by the time it boots the server has
already answered 200. This phase fixes the server side. Nothing in the
router changed.

## Mechanism, per surface

### Coolify / nginx (`docker/nginx.conf`) — the canonical site

1. `try_files $uri $uri/index.html @mf_fallback;`
   - A prerendered route (`/umrah-packages`, `/visas/turkey`, …) has a
     static `build/web/<route>/index.html` and is served with 200.
   - A real static file is served as itself.
2. `@mf_fallback` consults the `$mf_spa_fallback` map. Since Phase C
   (P0-01, 2026-11-16) the map is EXACT where the valid set is known,
   not prefix-granular: exact entries for the Dart-only routes
   (`/admin`, `/account`, `/services`, `/visas/oman|vietnam|cambodia|
   sri-lanka`), and a prefix survives only where the valid set can grow
   BETWEEN deploys because it lives in Firestore/CMS — `/package/`,
   `/book/`, `/visas/`, `/apply-visa/`, `/services/`, `/news/`,
   `/promo/` (single-segment only). Prerendered routes never reach
   the map, because try_files serves their static HTML first.
   - **Known SPA route →** `rewrite ^ /index.html break`: the app boots
     with a 200 and go_router owns the result (including its own
     branded 404 for paths that reach the app but match no route).
     (`break`, not `last`, since Phase C: it serves the file in this
     location's context, so the X-Robots-Tag below survives onto the
     response. Behaviour is otherwise identical.)
   - **Anything else →** `return 404`, and the server-level
     `error_page 404 /404.html` answers with the branded static page
     at `web/404.html` — still status 404, `no-store`, `noindex`.
   - **Transactional shell responses carry `X-Robots-Tag: noindex,
     nofollow`** (map `$mf_robots_tag`, applied in `@mf_fallback`):
     `/services`, `/account`, `/apply-visa/*`, `/book/*`. The shell
     carries the homepage canonical, so without the tag a crawler
     that does not run JavaScript would see an indexable homepage
     duplicate. `/admin` is not tagged (robots.txt Disallow already
     blocks crawling); `/visas/oman|…` are not tagged (real indexable
     pages — X5 prerenders them); `/promo/*` and `/news/*` are not
     tagged (new campaigns/posts must stay indexable once
     prerendered).
3. A missing static asset also 404s now, instead of receiving
   `index.html` under the wrong Content-Type. (The `.js` / `.wasm` /
   `.json` locations already returned bare 404s; their bodies are now
   the branded page too. Status unchanged.)

### Firebase Hosting (`firebase.json` + `web/404.html`)

Firebase's own priority order does the same job with no code:
redirects → exact static file → rewrites → custom 404 page.

- The old `** → /index.html` rewrite is replaced by **route-scoped
  rewrites**. Since Phase C (P0-01) there are 10: exact rewrites for
  the Dart-only routes (`/admin`, `/account`, `/services`) and globs
  for the 7 runtime-open families only (`/book/**`, `/package/**`,
  `/visas/**`, `/services/**`, `/news/**`, `/promo/**`,
  `/apply-visa/**`). The static-family globs (`/guides/**`,
  `/destinations/**`, `/info/**`, `/umrah-packages/**`,
  `/travel-agency-in-*`) are GONE — they were the same bug as the
  nginx prefix map: any bogus slug under them returned 200 homepage
  HTML. Prerendered routes need no rewrite — their static file wins
  first.
- The 9 legacy paths are **301 redirects** now (same targets as
  nginx), not shell rewrites: `/umrah`, `/mavensfly`,
  `/baku-tour-azerbaijan-travel`, `/4-countries-tour`,
  `/visa-assistancewith-mavensfly`, `/about-mavensfly`,
  `/mavensfly-umrah-packages`, `/28-days-umrah-packages`,
  `/saudi-airline-promo-2026` → `/promo/saudi-promo-tickets`.
  (Verify query-string preservation on the first Firebase deploy
  after this ships — the Firebase deploy itself is broken at the
  time of writing, so this file ships in Phase 2, when the deploy
  credential is repaired.)
- `X-Robots-Tag: noindex, nofollow` headers mirror nginx for the
  transactional patterns: `/apply-visa/**`, `/account`, `/services`,
  `/book/**`. (Firebase matches headers on the request path, so a
  later prerender under one of these sources would still be tagged
  — if a category or campaign family ever gains a prerender, its
  header entry must be narrowed first.)
- Anything matching neither a static file nor a rewrite falls to the
  **custom 404 page**: `web/404.html` in the deployed `build/web/`
  is served with a real 404 status. No `firebase.json` key is needed
  for this; the file's presence is the mechanism.
- `web/404.html` is deliberately dependency-free (system fonts, no
  Flutter bundle, no logo image): a 404 page must not 404 on its own
  assets. It carries `noindex, nofollow` and **no canonical** — a 404
  page must never claim to be a real page.

Flutter copies `web/404.html` into `build/web/` at build time, the
same way it copies `manifest.json` and `favicon.png`. **Verify this
on the first Flutter build after this change** (see checklist below);
if it does not land there, the Dockerfile/Hosting deploy must copy it
explicitly before this ships.

## www → non-www 301

- **Real mechanism: nginx.** A dedicated server block for
  `www.mavensflytravel.com` returns
  `301 https://mavensflytravel.com$request_uri` — path and query
  preserved. It sits before the main server block in
  `docker/nginx.conf`.
- **Why not firebase.json:** Firebase Hosting redirect/rewrite rules
  match on **path only** — there is no host condition (verified
  against the Firebase Hosting configuration docs, 2026-10-25). A
  `** → https://mavensflytravel.com/:splat` rule would redirect the
  apex to itself in a loop. So no such rule was added, deliberately.
  If `www` is ever pointed at Firebase Hosting instead of Coolify,
  the redirect must be done at the DNS / Firebase-console domain
  level, not in `firebase.json`.
- **Deploy-time dependency:** the nginx block only fires for traffic
  Traefik routes to the container. `docs/COOLIFY-DEPLOY.md` already
  attaches both `https://mavensflytravel.com` and
  `https://www.mavensflytravel.com` to the Coolify app — confirm both
  are still attached when this ships, or www requests never arrive.

## Verify after deploy (all three surfaces agree)

```bash
# Known prerendered route: 200, canonical present
curl -sI https://mavensflytravel.com/umrah-packages | grep -i "HTTP\|"
curl -s https://mavensflytravel.com/umrah-packages | grep -o 'rel="canonical"[^>]*'

# Known SPA-only route: 200, app boots (admin console)
curl -sI https://mavensflytravel.com/admin | head -1

# Unknown URL: 404 + branded page, NOT the homepage
curl -sI https://mavensflytravel.com/this-page-does-not-exist | head -1
curl -s https://mavensflytravel.com/this-page-does-not-exist | grep -o "<title>[^<]*"

# Phase C (P0-01): bogus slugs under STATIC families must 404 now
for u in /guides/nonexistent-slug /package/no-such-package /destinations/nowhere \
         /info/no-such-page /umrah-packages/nowhere-city /travel-agency-in-nowhere \
         /umrah-visa-assistance/oman; do
  curl -s -o /dev/null -w "$u -> %{http_code}\n" "https://mavensflytravel.com$u"
done
# Expected: all 404. Any 200 here means a prefix is back — do not ship past it.

# Phase C: transactional shell responses carry the noindex tag
curl -sI https://mavensflytravel.com/apply-visa/turkey | grep -i "x-robots-tag"
curl -sI https://mavensflytravel.com/services | grep -i "x-robots-tag"
curl -sI https://mavensflytravel.com/account | grep -i "x-robots-tag"
# Expected: "X-Robots-Tag: noindex, nofollow" on all three.
# And the tag must be ABSENT on a real page and on the homepage:
curl -sI https://mavensflytravel.com/ | grep -i "x-robots-tag" || echo "homepage: no tag (correct)"
curl -sI https://mavensflytravel.com/visas/oman | grep -i "x-robots-tag" || echo "oman: no tag (correct)"

# Phase C: the promo redirect is a server 301 now, query preserved
curl -sI "https://mavensflytravel.com/saudi-airline-promo-2026?utm_source=test" | grep -i "HTTP\|location"
# Expected: 301 → https://mavensflytravel.com/promo/saudi-promo-tickets?utm_source=test

# www: 301 to apex, path + query preserved
curl -sI "https://www.mavensflytravel.com/tours?x=1" | grep -i "HTTP\|location"

# Same unknown-URL probe against the Firebase surface
curl -sI https://mavensfly.web.app/this-page-does-not-exist | head -1
```

Expected: `200` / `200` / `404` / `301` / `404`. Any `200` on the
unknown URL means the old fallback is back — do not ship past it.

## Phase C (P0-01, 2026-11-16) — why the map changed shape

Phase B fixed soft-404s for paths matching NO route prefix. It did
not fix them for bogus slugs UNDER a real prefix, because the map
was prefix-granular: one alternation naming every route family, plus
`~^/(package|book|promo|apply-visa|info)/` and `~^/travel-agency-in-`.
On 16 Nov 2026 eleven bogus probes (`/guides/nonexistent-slug`,
`/package/no-such-package`, `/account` is real but the rest are not,
`/apply-visa/turkey` is real, `/news/some-story`, `/promo/xyz`, …)
all returned 200 with byte-identical homepage HTML (md5
`83458699…`). The class was unbounded: every new dynamic route was
a new duplicate, and Google had already indexed the named ones
(`/services`, the 4 Dart-only visa routes, `/saudi-airline-promo-2026`).

The fix is a routing-table decision, not a one-line change:

- **Static families go exact.** Guides (26), destinations (20),
  info pages (4) and cities (12 + 12) have static Dart data that
  matches the manifest exactly (verified 16 Nov: 0 diffs either
  way), and every one of them is prerendered — so they need no map
  entry at all. A bogus slug under them 404s at nginx. If a Dart
  slug ever lacks a manifest route, `check_spa_fallback.mjs` fails
  the build: the fix is a `routes.mjs` entry, never a map entry.
- **Runtime-open families keep a prefix.** Packages, visas,
  service categories, news posts and campaigns live in Firestore;
  the desk can publish a new slug between deploys and it must
  render. Those 7 prefixes (`/package/`, `/book/`, `/visas/`,
  `/apply-visa/`, `/services/`, `/news/`, `/promo/`) stay, as
  single-segment regexes. Bogus slugs under them still reach the
  shell — the accepted residual, bounded to those prefixes and
  listed in `check_spa_fallback.sh` so it stays a decision.
- **Dart-only routes go exact.** `/admin`, `/account`, `/services`
  and the 4 Dart-only visa countries (`/visas/oman|vietnam|
  cambodia|sri-lanka`) are named individually. The 4 visa routes
  are real pages: their proper fix is the X5 prerender, gated on
  the desk's PKR totals + the Oman sponsor question (owner item
  #1). The map entry keeps them working until then.
- **Transactional routes get `X-Robots-Tag: noindex, nofollow`.**
  `/services` (interim, until the P1-05 fate decision), `/account`,
  `/apply-visa/*`, `/book/*`. Without it the shell's homepage
  canonical makes them look indexable to crawlers that do not run
  JavaScript. The tag is applied in `@mf_fallback`, which is why
  the fallback rewrite changed from `last` to `break` (see the
  comment there). One subtlety the real-nginx run caught: the map
  is keyed on `$uri`, and `add_header` evaluates after the rewrite
  has set `$uri` to `/index.html` — so the value is captured first
  with `set $robots_tag $mf_robots_tag;` before the rewrite.
  `check_spa_fallback.sh` proves the header lands on the four
  tagged patterns and on nothing else (49/49 checks under real
  nginx 1.24.0, 16 Nov 2026).
- **`/saudi-airline-promo-2026` is a server 301 now** to
  `/promo/saudi-promo-tickets`, query preserved. The app redirect
  always redirected; only the query preservation was conditional.
- **Gates.** `tool/build/check_spa_fallback.mjs` runs in CI (deploy
  workflow, right after `check_routes_parity.mjs`): it proves the
  maps agree with the router, the manifest and the Dart data, with
  no nginx needed. `tool/build/check_spa_fallback.sh` runs in the
  Dockerfile's runtime stage, where nginx is installed: it lifts
  the maps + 301s + fallback pair out of the real config and asserts
  status + body + tag for ~50 URLs under real nginx.
- **Firebase ships second.** `firebase.json` carries the same
  rules (10 rewrites, 9 redirects, 4 header entries), but the
  Firebase deploy workflow is broken (credential), so it ships
  when that is repaired — Phase 2. The Firebase surface
  (mavensfly.web.app) still serves the old prefix behaviour until
  then; the canonical domain is unaffected.
