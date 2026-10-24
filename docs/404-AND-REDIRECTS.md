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
2. `@mf_fallback` consults the `$mf_spa_fallback` map — the list of
   paths the Flutter router actually owns, in prefix form (same list
   as `app_router.dart`: `/admin`, `/account`, `/track`, `/book/…`,
   `/package/…`, `/promo/…`, `/apply-visa/…`, `/info/…`, city
   landings, legacy redirect paths, …).
   - **Known SPA route →** `rewrite ^ /index.html last`: the app boots
     with a 200 and go_router owns the result (including its own
     branded 404 for paths that reach the app but match no route).
   - **Anything else →** `return 404`, and the server-level
     `error_page 404 /404.html` answers with the branded static page
     at `web/404.html` — still status 404, `no-store`, `noindex`.
3. A missing static asset also 404s now, instead of receiving
   `index.html` under the wrong Content-Type. (The `.js` / `.wasm` /
   `.json` locations already returned bare 404s; their bodies are now
   the branded page too. Status unchanged.)

### Firebase Hosting (`firebase.json` + `web/404.html`)

Firebase's own priority order does the same job with no code:
redirects → exact static file → rewrites → custom 404 page.

- The old `** → /index.html` rewrite is replaced by **21 route-scoped
  rewrites** (one per SPA route family: `/admin`, `/book/**`,
  `/package/**`, `/destinations/**`, …). Prerendered routes need no
  rewrite — their static file wins first.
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

# www: 301 to apex, path + query preserved
curl -sI "https://www.mavensflytravel.com/tours?x=1" | grep -i "HTTP\|location"

# Same unknown-URL probe against the Firebase surface
curl -sI https://mavensfly.web.app/this-page-does-not-exist | head -1
```

Expected: `200` / `200` / `404` / `301` / `404`. Any `200` on the
unknown URL means the old fallback is back — do not ship past it.
