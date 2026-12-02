# Agent 07 — Technical SEO

MavensFLY Travel & Tours · audited on 2 December 2026

## The answer in one minute

**The question:** can search engines find, read and list every page correctly, with one clear address per page?

- **Reading the pages: yes.** Every page is plain HTML. Each has one title, one description, one main heading and one correct "this is my real address" tag. Nothing depends on scripts. Wrong addresses give a proper "not found" answer.
- **Finding the pages: no.** 88 of the 167 pages (53%) cannot be reached by following links from the home page. 40 of them have no link from any page at all. The menu and the footer link to only 7 pages.
- **The visa page works against its own pages.** It sends 19 countries to WhatsApp. The site already has a full page for each of those countries, and nothing links to them.
- **The November move dropped some safeguards.** The old site kept 23 form pages out of Google, forwarded ten old addresses, served the logo file and rebuilt the sitemap dates. The new site keeps form pages open, forwards six addresses (through an insecure hop), has lost the logo file and carries a sitemap copied from the old site.
- **Old copies are still online** on three other web addresses.
- **What Google has actually listed: not measured.** I have no Search Console access. Nothing in this report is a statement about Google's index.

**The five things that matter most**

1. Give every page a link: a fuller footer, city links, and breadcrumbs that can be tapped. (A07-01, A07-17)
2. Make each visa card link to its own country page, with WhatsApp as the second button. (A07-02)
3. Stop the script that prints the visa list and the guides list twice. (A07-12)
4. One small server file change: keep form pages out of Google, forward old addresses in one clean step, restore the four lost redirects. (A07-03, A07-04, A07-05)
5. Rebuild the sitemap from the real files with real dates, and put the logo file back. (A07-06, A07-09)

Count: 22 findings. 2 High, 13 Medium, 6 Low, 1 Enhancement. 17 are verified problems, 4 are recommendations, 1 is an opportunity.

---

## What I looked at

- **All 174 page files of the public site**: 167 real pages, the "not found" page and 6 small redirect pages. I used the measured inventory and read the key files directly: the home page, the visa page, the server file (`nginx.conf`), `robots.txt`, `sitemap.xml` and the main script.
- **The crawl map.** I followed every link on every page, the way a search engine does, and counted how many clicks each page is from the home page.
- **The pages as a browser shows them.** All 167 pages and the "not found" page were opened in a real browser on the local copy, with scripts on, to see whether scripts change titles, tags or links. No clicks, nothing submitted.
- **What the live server answers**, from the measured evidence, plus 22 read-only requests of my own on 2 December 2026 to follow redirect chains and check old addresses, the logo address and the old Firebase addresses.
- **The sitemap** against the real folders, against the change history of each file, and against the old site's sitemap.
- **The hidden facts written for search engines** ("structured data") on every page, compared with what the visitor sees and with Google's published rules (read 2 December 2026).
- **The old site's server rules** kept in this repository, to see what the move kept and what it dropped.
- **A private test server** on a spare local port. It reads the site folder without changing it. I used it to prove that the server rules I recommend really work. On resuming this audit I ran them again; the results matched.
- **Colleagues' finished reports** (01, 05, 08, 13, 18), so I refer to their findings by number instead of repeating them.

I changed nothing on the website. I did not click or submit anything on the live site.

---

## What is working — keep it

1. **One clean address per page.** All 167 pages carry exactly one title, one description, one main heading and one "real address" tag that points to itself in the https form. No two pages share a title. No title is over 60 characters and no description over 160.
2. **A real "not found" answer.** Unknown addresses return status 404 with a branded page that is marked "do not list". This includes made-up names inside real folders. There are no fake "OK" pages on the main site.
3. **http and www forward cleanly.** Each takes one permanent redirect to `https://mavensflytravel.com` and keeps the rest of the address.
4. **Plain HTML.** All text and every link is in the page source. Scripts add no links and never change the title, description, address tag or heading.
5. **robots.txt is sound.** It is served exactly as written, blocks nothing a search engine needs, and names the sitemap. Google, Bing and the AI assistants' crawlers receive the same pages as visitors.
6. **The sitemap is valid.** It lists only live pages in their correct form. Its problem is the dates and how it is made, not its format.
7. **Links are written consistently.** All 4,910 internal links are in one clean style. None is broken. None points at a redirected address.
8. **The hidden data is honest.** It is present on every page and reads without errors. All 22 marked-up package prices match the price a visitor sees. There are no invented star ratings or reviews.
9. **The 26 guides and 20 destination pages are genuinely different** from one another, so each is safe to list as its own page.
10. **The server is well behaved.** It compresses pages, answers "not changed" correctly and never serves an old page after an update.
11. **Lighthouse's basic SEO checks score 100** on all 22 test runs. Those checks do not look at unlinked pages, redirects or hidden data, which is where the problems are.

---

## The crawl map

How many clicks from the home page, following links only:

| Distance from the home page | Pages |
|---|---|
| Home page | 1 |
| 1 click | 22 |
| 2 clicks | 45 |
| 3 clicks | 2 |
| 4 clicks | 9 |
| **Cannot be reached at all** | **88** |
| Total real pages | 167 |

- Of the 88, **40 have no link from any page**.
- The other 48 sit in **closed groups** that only link to each other. Examples: each "Umrah packages from <city>" page and its "travel agency in <city>" page; the four policy pages; `/services` and its 8 sub-pages together with flights, hotels, transport and group tickets.
- **58 of the 133 sitemap addresses** are among the unreachable pages. For those, the sitemap is the only way a search engine can find them.
- Scripts add no links, so the map is the same for a crawler that runs scripts.

Pages that cannot be reached today include: About, Hajj, Flights, Hotels, Transport, Group tickets, the trip planner, all four policy pages, all 24 city pages and 19 of the 20 visa country pages.

I simulated the link plan in A07-01 on the real link data. Result: every one of the 134 pages meant for Google is within 2 clicks of the home page, and none is unreachable.

---

## What is wrong (verified)

### High

**A07-01 — 88 of 167 pages cannot be reached from the home page; 40 have no link at all.**
The header, footer and bottom bar link to the same 7 pages everywhere. Search engines judge a page largely by the links pointing to it, so more than half the site looks unimportant, and visitors cannot reach it either.
Fix: a footer of about 24 links in four groups (Umrah & Hajj, Travel, Help, Company); a row of 12 city links on the Umrah packages page; the 12 "travel agency in" links on the About page; two missing cross-links. This is a visible change, so you approve a screenshot first. Colleagues describe the same gap from their side (A01-06, A08-01).

**A07-02 — The visa page sends 19 countries to WhatsApp instead of to its own country pages.**
Only the Umrah visa card links to a page. Turkey, UAE, UK and 16 more open WhatsApp with "fees confirmed on enquiry", although the site has a page for each with fees, documents and timings. 13 of those pages have no link from anywhere. Separately, no page links to any of the 19 online application pages.
Fix: each card's heading links to its country page; "Enquire on WhatsApp" stays as the second button. See also A01-07 and A08-02.

### Medium

**A07-12 — The visa list and the guides list are printed twice.**
The HTML already holds 20 visa cards and 26 guide rows. A script then adds them again. Measured in a browser: 40 cards on `/visas`, 52 rows on `/faqs`, every title twice. Two of the five menu pages look broken, and Google sees the doubled version when it runs scripts.
Fix: delete two short blocks in `assets/js/main.js`. Do it together with A07-02.

**A07-03 — 23 form pages are open to Google that the old site kept out.**
The 19 visa application pages, 3 booking pages and the sign-in page were marked "do not list" on the old site, on purpose. The new server sends no such instruction. These pages are forms, 50–94% identical to each other, and they compete with the real pages for the same words.
Fix: one server rule (tested). See "Exact rules" below. Related: A08-09.

**A07-04 — The six old-address redirects go through an insecure http address first.**
`mavensflytravel.com/umrah` goes to `http://…` and only then to `https://…`. From an old `http://www` link it takes four redirects. With a trailing slash (`/umrah/`) the redirect does not fire at all and a small "Redirecting…" page is served instead.
Fix: one lookup table in the server file (tested: one clean hop, query kept, trailing slash accepted). Related: A05-16, A18-17.

**A07-05 — Four old addresses that used to forward now show "Page not found".**
`/mavensfly-umrah-packages`, `/28-days-umrah-packages`, `/ramadan-umrah-package` and `/saudi-airline-promo-2026`. The project's own notes say the first two were added on 16 November because Google was still asking for them.
Fix: add them to the same lookup table. Agent 13 found two more old addresses still shown in a web index (A13-14); they belong in the same table.

**A07-06 — The sitemap is an unchanged copy of the old site's file.**
All 133 "last changed" dates are older than the files they describe (every page file was created on 21 November; the dates run from 29 October to 18 November). Nothing rebuilds the file, so the dates can never change. It also lists the empty reviews page.
Coverage is otherwise right: 34 real pages are not in the file; 25 of them are forms or utility pages that should stay out, and 9 are `/services` and its sub-pages (A07-18).
Fix: build the file with a small script before each publish. Rules below.

**A07-07 — An October copy of the old app still answers on two Google-hosted addresses.**
`mavensfly.web.app` and `mavensfly.firebaseapp.com` answer "OK" for any address, real or invented, with a 2 October copy, no "real address" tag and no "do not list" tag.
Fix: publish a redirect-only setup to that Firebase site so every address forwards to the real site. It needs the Firebase login. Test sign-in on the live site straight after, because sign-in uses one of those addresses. I could not test this.

**A07-08 — The staff address also serves the old public pages.**
`admin.mavensflytravel.com/umrah-packages`, `/visas`, `/contact` and others show the old storefront to anyone. Each points to the real site with an address tag, which limits the harm, but that tag is only a hint.
Fix: on that address, mark everything "do not list" and forward every non-console path to the real site. Not tested by me. Related: A05-12, A18-09.

**A07-09 — The logo address in the hidden data of all 167 pages returns "not found".**
Every page names `https://mavensflytravel.com/logo.png`. That file was not carried over; the logo now lives in `/assets/`.
Fix: copy the logo file to the site root. Nothing visible changes. Related: A13-06.

**A07-11 — 22 city pages declare a separate local agency in a city with no office.**
The hidden data on the Karachi, Islamabad and nine other cities' pages names a business "MavensFly Travel & Tours — Karachi" with no address, while the same page says the only office is in Lahore.
Fix: describe a service that covers that city, provided by the Lahore agency. Related: A13-01, A13-03, A08-07.

**A07-13 — The 5-day and 7-day Umrah pages are the same page with one digit changed.**
446 words each; 9 differ, each a "5" against a "7". Both say the shortest standard package is 8 days. Both are in the sitemap.
Fix (your decision): keep the 7-day page and rewrite it around the real 8-day / 7-night package; forward the 5-day address to the "short Umrah packages" page. Related: A08-06.

**A07-14 — On 64 pages, share previews print `&amp;` instead of `&`.**
The home page share title reads "Tours &amp; Visas". The "&" was encoded twice in the social tags. Google's title is not affected. I did not view the preview inside WhatsApp itself.
Fix: one search-and-replace in the social tags of the 64 pages.

**A07-17 — The breadcrumb on 166 pages has no links, and each shows a "Live URL:" label.**
"Home / Visit visas" is plain text; nothing can be tapped. A builder's label sits beside it. Meanwhile the hidden data on 137 pages describes a linked trail.
Fix: make each step a link and remove the label. Related: A08-11, A05-15.

### Low

**A07-10 — Hidden question-and-answer data on 16 pages describes 44 questions the visitor never sees.**
For example, six questions on the Umrah packages page exist only inside the hidden data. Google's rule is that marked-up content must be visible. Google stopped showing FAQ results on 7 May 2026, so this earns nothing there today.
Fix: show those questions on the page (good content), or remove the block.

**A07-16 — Two empty pages are open to Google.** `/reviews` says "No reviews published yet" and is in the sitemap. `/news` says "No announcements yet". Fix: mark both "do not list" until they have content. Related: A08-09, A13-09.

**A07-19 — The Bing fast-notification key file (IndexNow) was not carried over.** The owner notes say it is live. The key file returns "not found" and nothing sends the notifications any more. This affects Bing-family search only; Google does not use it. Fix: copy the key file across and add the notification to the publish routine.

---

## What I recommend (not broken today)

- **A07-18 (Medium) — `/services` and its 8 short sub-pages.** They repeat the subjects of the main pages, are not in the sitemap, and are neither promoted nor hidden. Keep `/services` as one overview, link it from the footer, and forward the 8 sub-pages to the full pages. Your decision. Related: A08-10.
- **A07-15 (Low) — Extra addresses for every page.** Each page also answers with a trailing slash, with `/index.html` and with a double slash. The address tag already handles this, so it is tidy-up. Four server lines (tested) turn them into redirects.
- **A07-20 (Low) — Head-tag tidy-up.** The same keywords line on all 167 pages (search engines ignore it); a 32-pixel icon where Google suggests larger than 48; one share image for every page; the brand spelt four ways at the end of titles.
- **A07-21 (Low) — Fuller hidden data.** Guides have no image and show no date. Prices have no "valid until" date. The Economy package is declared on 7 pages; declare it once, on its own page.

## Opportunity

- **A07-22 — An automatic check before every publish.** Most findings here are things a script can catch: unlinked pages, sitemap gaps, wrong dates, doubled encoding, a missing file. Agent 05 reports that the site has no checks at all (A05-09). This entry lists the technical SEO checks that workflow should include, and the same script can rebuild the sitemap.

---

## Exact rules for whoever implements this

All server rules below were run on my private test server against the real site files. Each behaved as described. They were not deployed anywhere.

### Sitemap rules

1. One entry for every folder that contains an `index.html`.
2. Skip a page if it has a redirect tag, a "do not list" tag, or an address tag that is not its own address.
3. Skip `/apply-visa/*`, `/book/*`, `/account`, `/track`; skip `/reviews` and `/news` until they have content; skip `/services/*` if they are redirected.
4. Address = `https://mavensflytravel.com` + folder path, no trailing slash.
5. Date = the date of the last change to that page's file (`git log -1 --format=%cs`), or better, the date its main text last changed.
6. No `priority` or `changefreq` (Google ignores both).

My 40-line prototype of these rules produces 133 addresses from today's files: the current list minus `/reviews`, plus `/services`; 130 dated 2026-11-22 and 3 dated 2026-11-28. It is in my scratch folder (`gen_sitemap.py`, `proposed-sitemap.xml`).

### Redirect rules (`nginx.conf` of the public site)

Above the server blocks:

```
map $uri $mf_legacy_target {
    default                               "";
    ~^/umrah/?$                           /umrah-packages;
    ~^/mavensfly/?$                       /tours;        # A13-14 suggests /about
    ~^/4-countries-tour/?$                /package/4-countries-tour;
    ~^/about-mavensfly/?$                 /about;
    ~^/baku-tour-azerbaijan-travel/?$     /package/baku-tour;
    ~^/visa-assistancewith-mavensfly/?$   /visas;
    ~^/mavensfly-umrah-packages/?$        /umrah-packages;
    ~^/28-days-umrah-packages/?$          /umrah-packages;
    ~^/ramadan-umrah-package/?$           /ramadan-umrah-packages-2027;
}
```

Inside the main server block, replacing the six `rewrite` lines:

```
if ($mf_legacy_target) { return 301 https://mavensflytravel.com$mf_legacy_target$is_args$args; }
```

Test result: all nine give one 301 straight to https, with the query string kept, with or without a trailing slash.

- If the staging address shares this file, use `absolute_redirect off;` and `return 301 $mf_legacy_target$is_args$args;` instead, so testers stay on staging. Tested as well.
- Still to add once you name the target: `/saudi-airline-promo-2026`, `/promo/saudi-promo-tickets`, and from A13-14 `/umrah-packagesdetails` and `/donate-and-apply-umrah-for-free`.
- Optional, one address per page (A07-15):

```
if ($request_uri ~ "^/index\.html(\?.*)?$")              { return 301 https://mavensflytravel.com/$1; }
if ($request_uri ~ "^(/[^?]+)/index\.html(\?.*)?$")      { return 301 https://mavensflytravel.com$1$2; }
if ($request_uri ~ "^(/(?!admin/)[^?]*[^/?])/+(\?.*)?$") { return 301 https://mavensflytravel.com$1$2; }
if ($request_uri ~ "^[^?]*//")                           { return 301 https://mavensflytravel.com$uri$is_args$args; }
```

- `/services` sub-pages, if you agree (A07-18): `/services/umrah-packages` → `/umrah-packages`; `/services/umrah-visa-assistance` → `/umrah-visa-assistance`; `/services/visit-visas` → `/visas`; `/services/international-tours` → `/tours`; `/services/flights-group-tickets` → `/flights`; `/services/hotels` → `/hotels`; `/services/transport` → `/transport`; `/services/ramadan-umrah-2027` → `/ramadan-umrah-packages-2027`.

### Header rules

Public site, above the server blocks:

```
map $uri $mf_robots_tag {
    default            "";
    ~^/apply-visa/     "noindex, follow";
    ~^/book/           "noindex, follow";
    ~^/account(/|$)    "noindex, follow";
}
map $host $mf_host_robots_tag {
    default                        "";
    staging.mavensflytravel.com    "noindex, nofollow";
}
```

Next to the existing `Cache-Control` line:

```
add_header X-Robots-Tag $mf_robots_tag always;
add_header X-Robots-Tag $mf_host_robots_tag always;
```

Test result: the form pages carry `noindex, follow`; ordinary pages carry no such header; the health check address still answers 200. Also put the same tag in the `<head>` of those 23 files, so the rule survives a change of server. Do not block these pages in `robots.txt`: a crawler must be able to open a page to see the instruction.

Staff address (console repository, `docker/nginx.conf`): a "do not list" header on everything served under `admin.mavensflytravel.com`, and a 301 to the same path on the real site for every request that is not part of the console. Not tested by me.

Old Firebase addresses: one hosting rule, `{ "regex": "/(.*)", "destination": "https://mavensflytravel.com/:1", "type": 301 }`. Check first that the real domain is not still attached to that Firebase site, or it could loop. Not tested by me.

---

## What I could not check

- **What Google or Bing has listed, how often they crawl, and which old addresses still get visits.** Needs Search Console, Bing Webmaster Tools or server logs.
- **Cloudflare settings.** No dashboard access. I measured only their visible effect.
- **Google's Rich Results Test and URL Inspection.** Not run. I checked the hidden data by reading it and comparing it with Google's published rules.
- **How WhatsApp and Facebook draw the share preview.** I report what the tags contain, not what the apps display.
- **The old Flutter app in a browser.** I read its raw answers only, so no test visit or enquiry was created.
- **The staging address.** It did not answer during the live checks.
- **Links from other websites, and rankings.** No tool or account available.
- Page speed, wording, local listings and security headers belong to other specialists.

## Questions for the owner

1. May the footer carry more links (Hajj, tours, flights, hotels, transport, group tickets, guides, destinations, About, the four policy pages)? Today the menu and footer reach only 7 pages. You would approve a screenshot first.
2. Do you want customers to use the online visa application pages and the sign-in page? No page links to them today. If yes, each country page should link to its form. If no, they can be retired.
3. Cambodia, Oman, Sri Lanka and Vietnam have an application page but no information page, and are not on the visa list. Do you sell these four visas?
4. May the 8 short `/services` sub-pages be forwarded to the main pages, keeping `/services` as one overview?
5. Do you have reviews and news ready to publish? Until then, both pages should be kept out of Google.
6. Is `mavensfly.web.app` still needed as a test address? Who holds the Firebase login needed to redirect it?
7. Was `/saudi-airline-promo-2026` printed, advertised or shared (QR codes, posts, ads)? It now shows "Page not found". Where should it lead: flights, group tickets or Umrah packages?
8. Who has access to Google Search Console and Bing Webmaster Tools for the domain? Access is needed to see which old addresses Google still asks for, and to resubmit the sitemap once it is corrected.
9. Please confirm there is no branch or representative office in any of the other 11 cities, so the hidden data can say "serves this city" instead of looking like a local branch.
