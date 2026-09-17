# mavensflytravel.com — `ERR_TOO_MANY_REDIRECTS` (apex domain)

**RESOLVED — confirmed 7 September 2026.** The apex now answers
`HTTP/2 200` (`curl -sSI https://mavensflytravel.com`), and the deploy
workflow's *Verify the public site took the new build* step polls it
successfully. The DNS change in §4 has been made. Everything below is
the diagnosis and the fix as written during the outage, kept as history:
do not re-edit the `@` A record on a working site, and treat §4 Step 4
(removing the Firebase custom domain) as the optional tidy-up it always
was.

**Status at the time of writing (historical): live outage on the apex
domain. `www.` works. Nothing in this repository can fix it — the fault
is in the DNS zone at Hostinger.** This document is the diagnosis and the
exact fix.

**The whole fix is one record:** in Hostinger's DNS editor, change the
`A` record for `@` from `199.36.158.100` to `16.171.198.162`, then add
the apex to the app's Domains in Coolify. Details in [§4](#4-the-fix--two-changes-10-minutes).

---

## 1. What the browser sees

```
https://mavensflytravel.com  →  301  →  https://mavensflytravel.com/   ← itself
```

The redirect target is the request URL, so the browser loops until it
gives up: `ERR_TOO_MANY_REDIRECTS`.

Reproduce it from any machine:

```bash
curl -sSI https://mavensflytravel.com | head -5
# HTTP/2 301
# location: https://mavensflytravel.com/
# x-served-by: cache-iad-…            ← Fastly (Firebase Hosting's CDN)
```

## 2. Why

The two hostnames resolve to **two different servers**:

| Hostname | Resolves to | What is there | Result |
|---|---|---|---|
| `mavensflytravel.com` (apex) | `199.36.158.100` | **Firebase Hosting** | 301 → itself → loop |
| `www.mavensflytravel.com` | `16.171.198.162` | **Coolify / nginx** (this repo's container) | 200, serves the real site |

The apex A record still points at Firebase Hosting from the earlier
`mavensfly.web.app` setup. In the Firebase console that custom domain is
configured as a **redirect**, and its destination is
`https://mavensflytravel.com` — the same hostname it is attached to. A
host that redirects to itself is an infinite loop by definition.

`firebase.json` in this repo is **not** the cause: it declares no
`redirects` block. The redirect is stored console-side, against the
custom domain.

## 3. Why this is urgent beyond the outage

`tool/seo/routes.mjs` sets `BASE = 'https://mavensflytravel.com'`, so
**every** canonical tag, Open Graph URL, JSON-LD `@id` and all 94
`sitemap.xml` entries point at the apex:

```bash
curl -sS https://www.mavensflytravel.com/sitemap.xml | head -3
# <url><loc>https://mavensflytravel.com/</loc>…
```

Google, Bing and every AI answer engine follow those URLs, hit the loop,
and index nothing. The prerendered SEO work in `tool/seo/prerender.mjs`
is currently unreachable to crawlers. Social shares (WhatsApp, Facebook,
LinkedIn) resolve `og:url` to the loop and render no preview card.

## 4. The fix — two changes, ~10 minutes

The loop lives on Firebase's servers, so the fastest fix is simply to
**stop sending traffic there**. Once the apex A record points at the
Coolify server, requests never reach Firebase and the redirect can never
fire — you do not have to touch the Firebase console at all.

This keeps `https://mavensflytravel.com` as the canonical host, which is
what every canonical tag, the sitemap and all existing backlinks already
assume. **Do not** switch the canonical to `www` instead — that would
invalidate the whole SEO surface to work around a five-minute DNS edit.

### Step 1 — Point the apex A record at the app server (Hostinger)

DNS for this domain is **Hostinger** — confirmed from the live zone:

```
NS   mavensflytravel.com  →  ns1.dns-parking.com. / ns2.dns-parking.com.
SOA  contact              →  dns.hostinger.com.
```

So the edit happens in Hostinger's DNS zone editor, not at Firebase:

1. Sign in to **hpanel.hostinger.com**
2. **Domains** → `mavensflytravel.com` → **DNS / Nameservers**
3. Find the **A** record with name `@` and value `199.36.158.100`
4. **Edit** it → change the value to **`16.171.198.162`** → set **TTL 300**
5. Save

Target state:

| Type | Name | Value | TTL |
|---|---|---|---|
| A | `@` | `16.171.198.162` | 300 |
| A | `www` | `16.171.198.162` | 300 |

`www` already points there and needs no change. Delete any other A record
on `@` — a leftover `151.101.x.x` Firebase/Fastly entry would keep some
visitors in the loop.

The apex A record currently carries **TTL 14400 (4 hours)**, so resolvers
that already cached it can take up to four hours to pick the change up.
Setting TTL to 300 now makes any future change propagate in minutes.

Also delete the verification record left over from the Firebase setup —
it does nothing once the apex leaves Firebase:

```
TXT  @  "hosting-site=mavensfly"
```

> **Two common causes ruled out for this domain:** there is no Cloudflare
> proxy in front of it (the nameservers are Hostinger's own), so the
> classic "Flexible SSL causes a redirect loop" cause does not apply; and
> there is no CAA record, so nothing will block Let's Encrypt in step 2.

### Step 2 — Let Traefik issue a certificate for the apex

In Coolify, open the application and make sure **both** hostnames are
listed in its Domains field:

```
https://mavensflytravel.com,https://www.mavensflytravel.com
```

Save and redeploy so Traefik requests a Let's Encrypt certificate
covering the apex. Until that certificate exists the apex will fail TLS
rather than load — that is expected for the few minutes in between.

### Step 3 — Verify

```bash
# apex must be 200, served by nginx (not Fastly)
curl -sSI https://mavensflytravel.com | head -6
#   HTTP/2 200
#   server: nginx

# a prerendered marketing route must be 200 with crawlable HTML
curl -sS https://mavensflytravel.com/umrah-packages | grep -o '<title>.*</title>'

# no hop anywhere
curl -sS -o /dev/null -w '%{num_connects} %{http_code}\n' https://mavensflytravel.com/
```

Then, in Google Search Console: **Settings → Crawl stats** to confirm the
loop is gone, and **Sitemaps → resubmit** `https://mavensflytravel.com/sitemap.xml`.

### Step 4 (optional, later) — tidy up Firebase

Nothing above requires it, but once the apex is verified working you can
remove the now-unused custom domain so it cannot cause confusion again:
Firebase console → **Hosting** → site `mavensfly` → **Custom domains** →
row `mavensflytravel.com` → **⋮** → **Delete / Remove domain**.

Leave `mavensfly.web.app` alone — it still serves as a staging URL and
currently returns 200.

## 5. Optional follow-up: one canonical host

Once the apex serves 200, add a `www → apex` 301 so the two hostnames
stop competing for the same rankings. In `docker/nginx.conf`, **above**
the existing `server` block:

```nginx
server {
    listen 80;
    listen [::]:80;
    server_name www.mavensflytravel.com;
    return 301 https://mavensflytravel.com$request_uri;
}
```

and change the main block's `server_name _;` to
`server_name mavensflytravel.com _;`.

**Do not add this until step 3 verifies.** Applied while the apex is still
looping, it takes down `www` too — the only hostname currently working —
and there is no way back except another deploy.
