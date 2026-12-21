# MavensFly SEO / GEO Master Plan (3 months, started 2026-07-07)

Owner goal: leads/bookings across all of Pakistan via Google, other search engines,
and AI answer engines (ChatGPT, Gemini, Perplexity, Google AI Overviews).
This file is the canonical working plan — update status as work lands.

## STATUS — 2026-07-19 (update)

**Infrastructure blockers are cleared.** The site was rebuilt/deployed on **self-hosted Coolify** (not Firebase Hosting — plan below still says Firebase in places; the *mechanism* changed, the *SEO approach* did not) and is live at **https://mavensflytravel.com** (+ www) with a valid Let's Encrypt certificate. See [COOLIFY-DEPLOY.md](COOLIFY-DEPLOY.md).

Done (shipped to production):
- ✅ **Blocker #1 — domain cutover.** mavensflytravel.com now serves the Flutter app (via Coolify), not the old Zyro parking page. DNS A-records at Hostinger → server; MX/email preserved.
- ✅ **Critical #2 / P1 — prerendered HTML per route.** `tool/seo/prerender.mjs` runs in the Docker build (node stage) and writes `build/web/<route>/index.html` for all 71 routes; nginx serves them (verified: unique title/H1/canonical/JSON-LD + real body per route). Crawlers and AI engines now see real content.
- ✅ Enhanced `robots.txt` (GPTBot/ClaudeBot/PerplexityBot/OAI-SearchBot/Google-Extended/Bingbot) + `web/llms.txt`, both served live.
- ✅ Structured data hardened: TravelAgency `@id` + WebSite node (entity graph), og:image + Twitter cards, single-H1 per page.
- ✅ **Departure-city + local-agency pages** (Lahore/Karachi/Islamabad/Faisalabad/Multan/Peshawar), Ramadan-2027 page, bookable tour packages, visa-fee+refusal depth — added to `tool/seo/routes.mjs` (auto-flow into sitemap).
- ✅ Firebase Auth authorized domains include the new domain.
- ✅ Google Search Console = a **verified domain property** (`sc-domain:mavensflytravel.com`) on `mavensflytravelandtours@gmail.com`.

**Owner-side tasks that are NOT code (do these to convert the technical foundation into rankings — especially the local pack for the new city pages):**
1. **Google Business Profile** — create/verify a Pakistan listing; primary category *Travel agency*, secondaries *Tour operator* / *Visa consultant*; add services, photos, WhatsApp. Biggest lever for "travel agency in {city}" + map pack. *(Highest ROI, pairs with the city pages.)*
2. **Google Search Console** — submit `https://mavensflytravel.com/sitemap.xml` (robots.txt already advertises it, so Google will also auto-discover); watch Coverage + soft-404. Request-index the top money pages.
3. **Bing Webmaster Tools** — import from GSC, submit the sitemap (IndexNow covers instant pings once wired).
4. **GA4** — mark WhatsApp-click and inquiry-submit as conversions; tie organic → leads.
5. **Backlinks / citations** — Pakistani travel + Umrah directories, consistent NAP (name/phone) across GBP, Facebook, Instagram, TikTok.
6. **Content cadence** — seasonal refreshes (Ramadan page yearly), `/news` posts, 2 guides/week per the calendar below.

## 0. Ground truth (audit findings, 2026-07-07)

| # | Finding | Severity |
|---|---------|----------|
| 1 | **mavensflytravel.com still serves the OLD Zyro site.** New Flutter site is only on mavensfly.web.app. Sitemap/canonical URLs reference the domain we don't control yet. | BLOCKER |
| 2 | **Flutter web renders via CanvasKit — crawlers see almost no text.** Every route serves the same index.html (same title/meta/schema). Only the `<noscript>` block + meta are readable. | CRITICAL |
| 3 | No Google Search Console / Bing Webmaster properties verified (as far as known). | HIGH |
| 4 | No Google Business Profile → invisible for "travel agency near me" / map pack. | HIGH |
| 5 | No per-route titles inside the Flutter app (`Title`/`Page(name:)` unused). | MEDIUM |
| 6 | Good foundations already: 71-URL sitemap, robots.txt, clean path URLs (`usePathUrlStrategy`), TravelAgency JSON-LD, meta/OG tags. | — |

Done 2026-07-07 (this session): keyword-first title + richer meta description,
og:image/twitter cards, expanded TravelAgency + WebSite JSON-LD, robots.txt with
explicit AI-crawler allowances (GPTBot, ClaudeBot, PerplexityBot, OAI-SearchBot,
Google-Extended), `web/llms.txt` for AI engines. **Needs `flutter build web --release`
+ `firebase deploy` to go live.** (Superseded: Coolify builds `main`; never run a
bare `firebase deploy`, it would publish the database rules. See `AGENTS.md`.)

## 1. Keyword strategy (Pakistan, B2C)

Volumes are Keyword-Planner-informed ESTIMATE RANGES; verify exact numbers in
Google Keyword Planner (owner's Google Ads account) + GSC once data flows.
Priority = volume × intent × winnability (SERPs held by local agencies, not OTA giants).

### Cluster A — Umrah (PRIMARY: highest value, winnable SERP)
| Keyword | Est. PK vol/mo | Intent | Target page |
|---|---|---|---|
| umrah packages / umrah package | 40k–90k (peaks pre-Ramadan) | Research | /umrah-packages |
| umrah packages from pakistan | 10k–20k | Comparison | / + /umrah-packages |
| umrah package price in pakistan | 5k–10k | Comparison | /umrah-packages (price table) |
| umrah packages from lahore / karachi / islamabad | 3k–8k each | Booking | city pages (new) |
| cheap / economy umrah package | 2k–5k | Booking | /package/umrah-economy-15 |
| 7/10/15/21 days umrah package price | 1k–3k each | Booking | package pages |
| ramadan umrah packages 2027 | spikes 10k+ (Nov–Feb) | Booking | seasonal page (publish by mid-Sept) |
| umrah visa price in pakistan | 5k–15k | Comparison | /umrah-visa-assistance |
| umrah visa requirements for pakistani | 2k–6k | Research | /umrah-visa-assistance |
| family / group / couple umrah package | 1k–3k each | Booking | guide + package pages |

### Cluster B — Visit visas (volume driver, lead gen)
| Keyword | Est. PK vol/mo | Target page |
|---|---|---|
| dubai visa price in pakistan / uae visit visa from pakistan | 20k–50k | /visas/uae |
| turkey visa for pakistani / turkey visit visa from pakistan | 15k–40k | /visas/turkey |
| uk visit visa from pakistan | 15k–35k | /visas/united-kingdom |
| schengen visa from pakistan (requirements/fees) | 10k–30k | /visas/schengen |
| thailand / malaysia visa for pakistani | 5k–15k each | /visas/thailand, /visas/malaysia |
| azerbaijan visa for pakistani | 3k–10k | /visas/azerbaijan |
| qatar / egypt / china / singapore / indonesia visa for pakistani | 1k–5k each | respective /visas/* |

### Cluster C — Tours
| Keyword | Est. PK vol/mo | Target page |
|---|---|---|
| baku tour package from pakistan | 3k–10k | /package/baku-tour |
| turkey tour package from pakistan | 3k–8k | tours page (new package) |
| dubai tour package from pakistan | 2k–6k | new package page |
| maldives / malaysia honeymoon package from pakistan | 1k–5k each | new pages |
| 4 countries tour from pakistan | low but exclusive | /package/4-countries-tour |

### Cluster D — Local ("rank in every city")
"travel agency in [city]" (2k–8k for Lahore/Karachi/Islamabad), "umrah travel
agents in [city]", "travel agency near me" (map pack → GBP). Build genuinely
useful **departure-city pages** (flight origins, group departure dates, pickup,
city-specific pricing) for: Lahore, Karachi, Islamabad/Rawalpindi, Faisalabad,
Multan, Peshawar, Sialkot, Gujranwala, Hyderabad, Quetta. NO doorway pages —
each page must have unique, real logistics content.

### Deprioritized (giant-owned, do not chase)
"cheap flights", "hotels in makkah", generic "flight booking" — sastaticket.pk,
bookme.pk, Skyscanner, Agoda own these. Long-tail flight content
("karachi to jeddah ticket price") only later, via guides.

## 2. Technical roadmap

### P0 — Domain cutover (Week 1) — BLOCKER
Firebase Hosting → Add custom domain `mavensflytravel.com` (+ www) → DNS
A-records at Hostinger/Zyro registrar. While in DNS: add GSC domain-property
TXT record. Old Zyro URLs mostly match new routes (Zyro /umrah-packages → same
slug), so link equity transfers; add redirects in firebase.json for the few
renamed paths (/visa-assistancewith-mavensfly → /visas, /about-mavensfly →
/about, /baku-tour-azerbaijan-travel → /package/baku-tour, /4-countries-tour →
/package/4-countries-tour, /mavensfly → /tours).

### P1 — Pre-rendered HTML per route — IMPLEMENTED 2026-07-07 (ahead of schedule)
Built: `tool/seo/routes.mjs` (71-route manifest: titles, descriptions, H1s,
content blocks, JSON-LD incl. Product/Offer with PKR prices, FAQPage, Service,
TouristTrip, TouristDestination, Article, BreadcrumbList) +
`tool/seo/prerender.mjs` (stamps build/web/<route>/index.html post-build,
regenerates sitemap.xml) + `tool/seo/deploy.ps1` (build → prerender → deploy).
Per-route in-app titles added in app_router.dart (`_titleFor`). Owner
instruction 2026-07-07: domain cutover deferred to LAST — all other work first.
Original spec (for reference):
Firebase Hosting serves exact-path static files BEFORE SPA rewrites. So:
build-time Node script `tool/seo/prerender.mjs` reads a route manifest
(`tool/seo/routes.json`: per-route title, description, H1, body HTML, JSON-LD,
canonical) and writes `build/web/<route>/index.html` for every sitemap URL —
each containing real crawlable HTML content + the standard Flutter bootstrap
(app hydrates over it for users). Also: dynamic package/CMS pages get entries
generated from Firestore export. Per-route `<link rel="canonical">`, unique
titles/descriptions, page-type JSON-LD (Product+Offer w/ real PKR prices on
packages, FAQPage on /faqs and guides, TouristTrip on tours, Article on guides,
BreadcrumbList everywhere). Update sitemap lastmod from the same manifest.
Inside Flutter: wrap routes in `Title(...)` so the rendered DOM title matches.

### P2 — Ongoing
- Core Web Vitals: keep deferred font loading, compress hero images (WebP),
  monitor via PageSpeed Insights (mobile).
- Bing Webmaster Tools (import from GSC) + IndexNow pings on deploy.
- hreflang en/ur when Urdu pages ship (Month 3).
- Keep robots.txt AI-bot allowances + llms.txt current.

## 3. Content calendar

**Month 1 — money pages.** Rewrite /umrah-packages hub (price table by
duration/hotel class, answer-first intro, FAQ), 3 package pages with real
prices/dates/inclusions, /umrah-visa-assistance (requirements checklist, fees
table, processing time), Lahore/Karachi/Islamabad departure pages.
**Month 2 — visas + guides.** All 15 /visas/* country pages: requirements,
documents checklist, fees in PKR, processing days, refusal reasons, updated
monthly ("Last updated" date). 10 /guides/* written properly (how to perform
umrah step-by-step, ihram, ziyarat, packing, best time, family umrah). Ramadan
2027 packages page live by 15 Sept. 7 more city pages.
**Month 3 — GEO + Urdu.** FAQPage schema everywhere real FAQs exist; Urdu
versions of top 5 Umrah pages (hreflang); 2 guides/week cadence; PR asset #2.

Content rules (SEO+GEO): answer in first 150–200 words; H2 = real questions;
tables for prices/durations; specific numbers everywhere (PKR, km, days,
timings); named sources (Nusuk, Saudi MOFA, embassy pages); genuine "last
updated" dates; original photos when owner supplies them.

## 4. Local SEO
GBP (needs owner: office address or service-area business + verification) →
primary category "Travel agency", secondary "Tour operator", "Visa consultant".
Weekly posts, review-ask flow after every booking (WhatsApp message with direct
review link), respond to all reviews. NAP consistency: same name/phone across
site, GBP, Facebook, Instagram, TikTok, directories (Pakistan Yellow Pages,
Yelu.pk, BusinessList.pk, TripAdvisor operator listing).

## 5. GEO / AIO
- Access: robots.txt AI bots allowed ✓, llms.txt ✓, prerendered HTML (P1) is
  the real unlock — AI crawlers don't execute JS at all.
- Target prompt set (track monthly, manual or via AI-visibility tool):
  1. best umrah package from pakistan with prices
  2. how much does umrah cost from pakistan 2026
  3. trusted umrah travel agency in lahore
  4. umrah visa requirements for pakistani citizens
  5. 7 day umrah package price from karachi
  6. cheapest month for umrah from pakistan
  7. family umrah package for 4 from islamabad
  8. baku tour package from pakistan cost
  9. is baku visa easy for pakistani
  10. turkey visit visa requirements for pakistani
  11. dubai visa price for pakistani 2026
  12. schengen visa tips pakistan first time
  13. maldives honeymoon package from pakistan price
  14. how to choose umrah agent pakistan avoid fraud
  15. ramadan umrah package 2027 from pakistan
- KPIs: mention rate + citation rate across ChatGPT, Gemini, Perplexity, AI
  Overviews for the prompt set; baseline in Month 2, improve Month 3+.

## 6. Measurement & cadence
- GSC (post-verification): weekly — coverage, non-brand impressions/clicks, new
  queries with impressions>100 & position>10 → optimize or create page.
- GA4: organic sessions → WhatsApp clicks / form submits / bookings (mark as
  conversions). Firebase Analytics already available.
- Rank tracking: the ~25 keywords above, weekly, from a PK location (SERP
  checks must be done from Pakistan or with PK geo tools — not US results).
- Business: leads/mo from organic (CRM source field), lead→booking %, revenue.

### Honest expectations (agreed baseline)
- Wk 2: domain live, GSC verified, indexation started, GBP live. (Infrastructure results, not rankings.)
- Wk 4: 50+ URLs indexed, first non-brand impressions, map-pack visibility in home city.
- Wk 8: 300–1,000 non-brand clicks/mo, first organic leads, 20+ reviews.
- Wk 12: 1,500–4,000 organic sessions/mo, 50–150 organic leads/mo, top-10 for 3–5 long-tail/city Umrah terms.
- 100,000 customers/mo is not achievable via SEO in any market this size —
  Pakistan's biggest OTA does ~1M visits/mo at 1–3% conversion. A realistic
  12-month ceiling done right: 30k–80k sessions/mo, 500–2,000 leads/mo.
  No shortcuts (doorway pages, spun content, bought links) — they trigger
  Google spam filters and would kill the domain.
