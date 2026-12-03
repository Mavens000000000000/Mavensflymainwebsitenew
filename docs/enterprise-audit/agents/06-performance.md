# Pre-rendering and front-end performance — report for the owner

*This page was written out from the specialist's own data file (`06-performance.json`) by the Chief Auditor: the specialist's run was cut off twice by machine restarts after its findings were saved and checked, but before it wrote this plain-language report. Nothing here was added or changed.*

## The short version

The public site is built the right way for speed: every page is complete HTML before any script runs, nothing jumps on phones (layout shift 0 on all 168 pages), scripts are light and desktop passes all three targets in the lab. On a phone with slow mobile data, however, the lab test shows the main picture arriving in 3.9 to 7.0 seconds on all 16 tested pages against a target of 2.5 (Lighthouse, simulated slow 4G, from a US test server; lab numbers, not real visitors). The causes are few and fixable without changing the design: oversized picture files, nine off-screen pictures loaded up front on the home page, the top picture marked "load last" on 166 pages, heavy logos and a Google font stylesheet. On a private copy with the fixes applied the main picture arrived in 2.6 s instead of 8.5 s on the home page and 2.7 s instead of 7.7 s on the packages list. While testing I also found three display bugs caused by scripts rewriting finished pages: /visas and /faqs print a list twice and /umrah-packages loses its "Book now" buttons.

## What I looked at

- evidence/LIGHTHOUSE.md, lighthouse.json and all 34 raw Lighthouse reports (network requests, LCP element and phases, render blocking, image, cache, JavaScript and third-party audits)
- evidence/LIVE.md and live.json (compression, cache headers, Cloudflare cache status, first-byte times, redirects) plus 8 read-only GET requests of my own to the live site on 2 December 2026
- evidence/SWEEP.md, sweep.json and inventory.json (rendered vs HTML words, image natural vs shown size, layout shift, scripts and stylesheets per page)
- Source of the public site: index.html and the package, listing, visa, service and form templates, assets/css/site.css, all 15 files in assets/js, nginx.conf, Dockerfile, manifest.json
- Rendering check in a real browser on the local copy: all 167 pages loaded with scripts off and on and compared (text, links, images, node count)
- Before/after experiment: 11 patched copies of the site in the audit scratch folder, 150+ Lighthouse runs with simulated and applied throttling on three templates
- Re-encoding of all 12 photos and both logos in the scratch folder to measure achievable file sizes
- Web research on 2 December 2026: Lighthouse throttling documentation, Chrome/web.dev LCP guidance, Pakistan mobile speed figures

## What is working — keep it

- **Pages are real, finished HTML. No framework has to run before content appears.** Real-browser comparison on the local copy: on 160 of 167 pages the main content is identical with scripts off and on; the other 7 are the 3 booking pages and the Umrah visa page (bank details added by script) and the 3 pages with the bugs in A06-05 and A06-06.
- **Nothing jumps while the page loads on a phone.** CLS 0.000 on all 16 phone pages in LIGHTHOUSE.md and 0 on all 168 pages at phone and tablet width in sweep.json; site.css sets aspect-ratio on card images. Desktop maximum 0.022.
- **Scripts are light and do little work, so taps should respond quickly.** Total Blocking Time 26-107 ms (median 62 ms) across 28 live phone runs; first-party script is about 30 KB compressed on 142 pages; no scroll, resize or timer loops in assets/js; the Firebase SDK is downloaded only when a form is actually submitted (mf-firebase.js).
- **HTML is small and well compressed.** LIVE.md: every page is 4.4-8.6 KB on the wire with Brotli (14-34 KB uncompressed); DOM size median 286 elements.
- **Modern delivery basics are in place.** HTTP/2 on every request and HTTP/3 advertised (alt-svc h3) in live.json; no redirect on canonical addresses; back/forward cache eligible in 28 of 28 phone runs; no console errors; no third-party cookies.
- **Desktop already meets all three targets in the lab.** LIGHTHOUSE.md desktop rows: LCP 1.1-1.7 s, TBT 0 ms, CLS at most 0.009 on the six tested pages.
- **The home page banner is prioritised correctly; it is the pattern to copy to the other 166 pages.** index.html line 126 uses fetchpriority="high" with no lazy-loading; Lighthouse passes "LCP request discovery" on / only.
- **Fonts are requested sensibly: two files, swap enabled, preconnect present.** Google stylesheet uses display=swap; Lighthouse font-display passes in 28 of 28 runs; only Montserrat and Nunito Latin files are fetched (75 KB).
- **The same 12 photos are reused across 168 pages, so later pages in a visit mostly reuse pictures already downloaded.** inventory.json assets: 12 JPEG photos serve 724 <img> tags.
- **Moving the storefront from the Flutter app to static HTML removed megabytes of required code.** docs/ARCHITECTURE.md records the Flutter storefront needing 2.5 MB compressed before first paint; the static pages need about 60 KB of CSS and script.
## What is wrong (verified)

### A06-01 · High · Photos are far bigger files than a phone needs: one size, JPEG only; the Kaaba hero is 323 KB on 33 pages

- **Where:** All 12 photos in /assets, used by 724 <img> tags on 168 pages; worst on /, /umrah-packages, /destinations and the 14 /umrah-packages/<city> pages
- **Evidence:** inventory.json: 724 <img> tags, none has srcset, none sits in a <picture>, every photo is a JPEG in one size. kaaba-hero.jpg is 323,155 bytes (1200x810) and is the top picture on 33 pages (sweep.json, phone); kaaba-card.jpg is 218,293 bytes. sweep.json: pictures downloaded on a phone first view: median 270 KB per page, 1,168 KB on /, 1,114 KB on /umrah-packages, 921 KB on 12 city pages; 37 pages over 500 KB. Lighthouse (live, phone) "Improve image delivery" estimates 94 to 932 KiB wasted per tested page. I re-exported every photo in the scratch folder with ffmpeg/libwebp: a phone-shaped crop of the hero (540x810, the strip a phone actually shows) is 129 KB against 323 KB; a plain same-size WebP of the hero saves only 1.5% (318 KB), so a "convert to WebP" switch alone will not fix it. Card photos at 640 px wide: madinah 71 to 23 KB, office 104 to 25 KB, visa-paris 99 to 37 KB. My before/after test: a private copy of the site with the fix applied (in the audit scratch folder, nothing published), served by the same nginx setup over HTTP/2, Lighthouse 12.8.2 phone preset with applied slow-4G throttling (1.47 Mbps, 562 ms added per request, processor slowed 4x), Tag Manager blocked, median of 3 runs. Lab numbers, not real visitors. Step "smaller pictures" (includes the smaller logos of A06-04): LCP 6.6 to 2.6 s on /, 7.2 to 2.7 s on /umrah-packages, 2.3 to 1.9 s on /package/umrah-economy-15. Phone and desktop screenshots of the patched copy matched the original (scratch shots home-m-a0.jpg / home-m-a5.jpg).
  - `evidence:SWEEP.md:228` — "`/assets/kaaba-hero.jpg`: file 1200x810, shown 390x837 on a 390px screen (57 pages, e.g. `/`)"
  - `evidence:LIGHTHOUSE.md:112` — "- performance: Improve image delivery (Est savings of 932 KiB)"
- **Today:** Every photo exists once, as a JPEG, and every screen downloads that same file. A phone showing a 340 px wide card downloads the 900 px file; a phone showing the middle strip of the Kaaba photo downloads all 1200 px of it. On desktop the opposite happens on some pages: a 422 px or 563 px wide photo is stretched across a 1440 px banner (/hotels, /transport).
- **Why it matters:** The top picture is the last big thing to appear on every page. On a slow phone connection its size decides how long the visitor looks at a dark box. This was the largest single gain in my test: the top picture appeared 4.0 s sooner on the home page and 4.6 s sooner on the packages list.
- **What to do:** One-time picture job for the 12 photos. (1) Export each as WebP in two widths (640 px and full width) and add srcset and sizes to every card image. (2) For the banner at the top of each page add a phone version (a portrait crop of the same photo, about 540x810) with <picture><source media="(max-width:480px)">, plus one CSS line `.hero-bg picture{display:contents}`. (3) Re-export the three busiest files (kaaba-hero, kaaba-card, kaaba-vip) from the original high-resolution photo at moderate quality; the dark overlay hides the difference. (4) Change the same file names inside assets/js/main.js and assets/js/group-e.js, because those scripts set image addresses again after the page loads (see A06-10). Approve with before/after screenshots.
- **What you gain:** The first screen of the home page and the packages list shows its picture several seconds sooner on slow mobile data, which is when visitors decide to stay or leave; mobile data use per page falls by more than half.
- **Effort:** M · **Needs your approval:** yes (visual)

### A06-02 · High · Home page downloads 1.17 MB of pictures at once: 9 pictures below the first screen are not lazy-loaded

- **Where:** / (index.html lines 217-375) and the footer logo on all 168 pages
- **Evidence:** index.html: the 9 <img> tags for the package cards, the "why" photo, the service cards and the office photo carry no loading attribute, so the browser fetches them all immediately. lighthouse-raw/home-mobile-2.json network-requests: 9 image requests start within 10 ms of each other, 1,169,635 bytes of images out of 1,455,772 total; the home page has the slowest lab LCP of the 16 tested pages (7.0 s median, phone). SWEEP.md lists logo-white.png (footer, 68,589 bytes) as below the fold and not lazy on 168 pages. My before/after test: a private copy of the site with the fix applied (in the audit scratch folder, nothing published), served by the same nginx setup over HTTP/2, Lighthouse 12.8.2 phone preset with applied slow-4G throttling (1.47 Mbps, 562 ms added per request, processor slowed 4x), Tag Manager blocked, median of 3 runs. Lab numbers, not real visitors. Adding loading="lazy" to these images: LCP 8.5 to 6.6 s on /, image bytes in the first load 1,141 to 832 KB; on /package/umrah-economy-15 (footer logo only) LCP 2.7 to 2.3 s.
  - `site:index.html:227` — "<img src="/assets/kaaba-card.jpg" alt="The Kaaba in Makkah with pilgrims in the courtyard">"
  - `site:index.html:422` — "<img src="/assets/logo-white.png" alt="MavensFLY Travel &amp; Tours" height="40">"
- **Today:** Opening the home page on a phone starts ten picture downloads together: the Kaaba banner plus nine pictures the visitor has not scrolled to. They share the same slow connection, so the banner arrives late.
- **Why it matters:** The home page is the most visited entry point and it is the slowest page in the lab test. Eight of those pictures are wasted for every visitor who taps WhatsApp or a menu link without scrolling.
- **What to do:** Add loading="lazy" decoding="async" to the 9 images in index.html (lines 217, 227, 237, 290, 322, 330, 338, 346, 375) and to the footer logo on every page. No picture changes, only when it is fetched.
- **What you gain:** The home page banner appears about 2 seconds sooner on slow mobile data and the page uses 300 KB less data for visitors who do not scroll.
- **Effort:** S · **Needs your approval:** no

### A06-03 · High · The top picture is marked "load last" on 166 of 167 pages, so the largest element starts downloading late

- **Where:** Every page except the home page: 166 pages plus 404.html (the <img> inside <div class="hero-bg">)
- **Evidence:** Source: 167 HTML files have loading="lazy" on the hero image; only index.html has fetchpriority="high" and no lazy. sweep.json: the hero image is the largest painted element on all 168 pages. Lighthouse (live, phone) fails "Largest Contentful Paint image was lazily loaded" in 25 of 28 runs, i.e. on all 15 tested pages other than the home page, and the "LCP request discovery" check. lighthouse-raw/package__umrah-economy-15-mobile-2.json network-requests: site.css, both logos and the scripts are requested at 504-506 ms, the hero madinah.jpg only at 833 ms, after the Google Fonts stylesheet has finished at 764 ms. Across the inner-page runs the measured wait before the hero request starts is 294-531 ms even with no throttling, against 12-38 ms on the home page. My before/after test: a private copy of the site with the fix applied (in the audit scratch folder, nothing published), served by the same nginx setup over HTTP/2, Lighthouse 12.8.2 phone preset with applied slow-4G throttling (1.47 Mbps, 562 ms added per request, processor slowed 4x), Tag Manager blocked, median of 3 runs. Lab numbers, not real visitors. Removing lazy and adding fetchpriority="high": LCP 3.2 to 2.7 s on /package/umrah-economy-15. On /umrah-packages the rig showed no change (7.7 to 7.9 s) because its 323 KB hero dominates and the rig shares bandwidth equally between files; real networks give a high-priority image precedence.
  - `site:package/umrah-economy-15/index.html:132` — "<div class="hero-bg"><img id="dHeroImg" src="/assets/madinah.jpg" alt="Al-Masjid an-Nabawi in Madinah at golden hour" loading="lazy"></div>"
  - `site:umrah-packages/index.html:132` — "<div class="hero-bg"><img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" loading="lazy"></div>"
- **Today:** On every page except the home page the banner photo carries loading="lazy". The browser therefore waits until both stylesheets have arrived and the layout is known before it even asks for the photo, while the two logos and the scripts are fetched first.
- **Why it matters:** The banner photo is the biggest thing on the first screen of every page. Starting it late adds a delay to every landing page that Google sends visitors to (packages, visas, city pages, guides).
- **What to do:** In all 167 files change the hero <img> from loading="lazy" to fetchpriority="high" (exactly what index.html line 126 already does). A search-and-replace on `<div class="hero-bg"><img`; nothing visible changes.
- **What you gain:** Every landing page other than the home page shows its banner sooner, most on slow connections; this is the cheapest sitewide speed fix.
- **Effort:** S · **Needs your approval:** no

### A06-05 · High · /visas shows every country card twice (40 cards) and /faqs lists every guide twice (52 rows)

- **Where:** /visas (#visaGrid) and /faqs (#guideList); cause in assets/js/main.js lines 216-233
- **Evidence:** The lists are already in the HTML files (visas/index.html line 137, faqs/index.html line 167). main.js then appends the same items again without emptying the container. Checked in a real browser on the local copy (script dup_check.cjs): /visas has 20 .visa-card with scripts off and 40 with scripts on, 20 duplicate titles; /faqs has 26 guide rows with scripts off and 52 with scripts on. SWEEP.md shows the same thing as +371 words rendered on /visas. Evidence screenshot visas--desktop-s01.jpg: after Germany and Greece the grid starts again at "Saudi Arabia - Umrah". /visas is 9,886 px (11.7 phone screens) long; with the second copy removed it is 6,101 px (7.2 screens).
  - `site:assets/js/main.js:217` — "var g=$('visaGrid');"
  - `site:assets/js/main.js:226` — "g.appendChild(card);"
- **Today:** A visitor on /visas scrolls through Saudi Arabia to Greece and then sees Saudi Arabia to Greece again. On /faqs the list of 26 guides is printed twice in a row.
- **Why it matters:** /visas is in the main menu and is the entry page for 19 visa products. A list that repeats itself looks like a broken site and makes the page 4.5 phone screens longer than it should be.
- **What to do:** In assets/js/main.js delete the two blocks that build #visaGrid and #guideList (lines 216-233), since the HTML already contains both lists; or, as the smallest change, make each block return when the container already has children.
- **What you gain:** The visa page stops looking broken and becomes a third shorter; visitors reach the fee notes and the WhatsApp links with less scrolling.
- **Effort:** S · **Needs your approval:** yes (visual)

### A06-06 · High · /umrah-packages: the script deletes the "Book now" button from the three Umrah package cards

- **Where:** /umrah-packages (#pkgList); cause in assets/js/main.js renderList(), lines 162-190 and 214
- **Evidence:** umrah-packages/index.html line 171 contains, for each of the three Umrah packages, both "View package" and a primary button `Book now` linking to /book/<id>. main.js runs renderList() on every load, empties #pkgList and rebuilds the ten cards from its own template, which has only one button; the string "Book now" does not occur anywhere in main.js. Checked in a real browser on the local copy (script list_diff.cjs): cards 1-3 differ, with scripts off the text ends "View package -> Book now ->", with scripts on it ends "View package ->"; script js_overwrite.cjs reports 3 links lost on this page and on no other. Evidence screenshot umrah-packages--mobile-s03.jpg shows the Economy Umrah card with a single "View package" button.
  - `site:umrah-packages/index.html:171` — "<a class="btn btn-primary" href="/book/umrah-economy-15">Book now →</a>"
  - `site:assets/js/main.js:185` — "var cta=p.kind==='umrah'?'View package →':'View tour →';"
- **Today:** The page file was given a "Book now" button, but the script that draws the list was not updated, and it replaces the file's cards a moment after the page opens. Visitors never see the button; Google, which reads the file, does.
- **Why it matters:** This is the main selling page. The primary button on each Umrah card is removed for every visitor, so the only way to book is to open the package page first.
- **What to do:** Stop renderList() from running on first load when #pkgList already has cards (one-line guard at main.js line 214), and add the "Book now" link to the card template at line 186 so the cards keep it after a visitor uses a filter. Confirm with the owner that the button is wanted.
- **What you gain:** Restores a one-tap path from the packages list to the booking form for the three Umrah packages.
- **Effort:** S · **Needs your approval:** yes (visual)

### A06-04 · Medium · Two logo files weigh 129 KB to draw a 111x44 px logo, on every page, and are fetched before the banner photo

- **Where:** /assets/logo.png and /assets/logo-white.png, used on all 168 pages (header and footer)
- **Evidence:** inventory.json assets: logo.png 60,494 bytes (568x225), logo-white.png 68,589 bytes (1200x438). SWEEP.md: shown at 111x44 and 110x40 on a phone (141x56 in the desktop header). Lighthouse (live) "Properly size images" on /: logo-white.png 97% wasted, logo.png 88% wasted. On /package/umrah-economy-15 the two logos are 129 KB of a 458 KB page and both are requested before the hero photo. Re-exported in the scratch folder at three times the displayed size: logo 17 KB (340x134 WebP), white logo 11 KB (330x120 lossless WebP), 28 KB together.
  - `evidence:SWEEP.md:224` — "- `/assets/logo.png`: file 568x225, shown 111x44 on a 390px screen (168 pages, e.g. `/`)"
  - `evidence:SWEEP.md:225` — "- `/assets/logo-white.png`: file 1200x438, shown 110x40 on a 390px screen (168 pages, e.g. `/`)"
- **Today:** The header logo is a 568 px wide PNG and the footer logo a 1200 px wide PNG. Both are downloaded in full on every page, including the footer one that sits several screens down.
- **Why it matters:** On an inner page the two logos are more than a quarter of everything downloaded, and they travel ahead of the banner photo on a slow connection.
- **What to do:** Replace both with right-sized files: best an SVG from the designer (a few KB, sharp at any size); otherwise a 340 px wide WebP or PNG for the header and a 330 px one for the footer. Add width and height attributes, and loading="lazy" on the footer logo. Check a before/after screenshot of the header.
- **What you gain:** About 100 KB less mobile data on every page view and a faster first screen on every page, for a change nobody can see.
- **Effort:** S · **Needs your approval:** yes (visual)

### A06-07 · Medium · Fonts come through a Google stylesheet that blocks first paint; self-host the two font files (but do not preload them)

- **Where:** All 168 pages (<head> lines 38-40)
- **Evidence:** Every page loads https://fonts.googleapis.com/css2?... as a render-blocking stylesheet from a third-party server, then two font files from fonts.gstatic.com (Montserrat 35.5 KB, Nunito 39.2 KB, 75 KB together). Lighthouse (live, phone, 28 runs) estimates the Google stylesheet costs 758-918 ms of render blocking (median 794 ms) under simulated slow 4G. font-display=swap and both preconnect hints are present, which is good. The stylesheet itself is served with cache-control "private, max-age=86400", so it is fetched again every day. I tested self-hosting on scratch copies. With the two fonts preloaded, LCP got worse under applied slow-4G throttling (2.6 to 3.8 s on /, 2.7 to 3.5 s on /umrah-packages) because 75 KB of fonts then competes with the banner photo. Lantern-simulated runs of the same copies showed first paint moving from 2.8 to 0.9 s on /.
  - `site:index.html:40` — "<link href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;500;600;700;800&display=swap" rel="stylesheet">"
  - `evidence:LIGHTHOUSE.md:67` — "- performance: Render blocking requests (Est savings of 1,110 ms)"
- **Today:** Before anything can be painted the phone must open a connection to fonts.googleapis.com and download a 13 KB stylesheet (1.2 KB compressed), then open another connection to fonts.gstatic.com for the fonts.
- **Why it matters:** Two extra servers must be contacted on every first visit, and a third party sits in the critical path of every page. On a slow connection that is most of a second before the first paint.
- **What to do:** Copy the two Latin woff2 files into /assets/fonts/ (both fonts are open-licensed), add two @font-face rules with font-display:swap at the top of site.css, and delete the three Google lines from the <head> of every page. Do not add <link rel="preload"> for the fonts: in my test that slowed the banner photo. Give woff2 the long cache lifetime of A06-08.
- **What you gain:** First text appears sooner on slow connections and the site no longer depends on Google's font servers being reachable from the visitor's network.
- **Effort:** S · **Needs your approval:** no

### A06-08 · Medium · Browser and Cloudflare caches are short and reset on every deploy; in the live check no photo or logo was served from Cloudflare's cache

- **Where:** nginx.conf cache rules; all files under /assets, /icons, manifest.json
- **Evidence:** nginx.conf sends images with max-age=3600 and CSS/JS with max-age=86400; no file name carries a version. Live responses show images at max-age=14400 (4 hours) and CSS/JS at 86400. LIVE.md static assets table: of the 14 photo and logo files, 8 were REVALIDATED and 6 were MISS at Cloudflare, none HIT; live.json shows those requests took 407-524 ms to first byte after the TLS handshake against 39-84 ms for files that were HIT. My own sample on 2 December 2026 ($ curl -s -D - https://mavensflytravel.com/assets/kaaba-hero.jpg, twice): HIT with 117 ms first byte from one Cloudflare location, then REVALIDATED with 514 ms from another. live.json: 206 of 207 files carry the same Last-Modified, Sat 28 Nov 2026 01:22:09 GMT, the deploy time (kaaba-hero.jpg last changed in git on 21 Nov), so every deploy changes the ETag of every file and a returning browser downloads unchanged pictures again. manifest.json is requested on every page with no-cache (DYNAMIC). Lighthouse (live) "Use efficient cache lifetimes" flags 9 to 22 files per page.
  - `site:nginx.conf:66` — "add_header Cache-Control "public, max-age=3600" always;"
  - `site:nginx.conf:19` — "#   images 1h; CSS/JS 1 day and NOT immutable — the files are not"
- **Today:** A visitor who returns the next day (common when comparing Umrah packages over several days) has every picture, the stylesheet and the scripts re-checked or re-downloaded. With few visitors per hour, Cloudflare's own copy of each picture is usually stale too, so even first-time visitors wait for the origin server.
- **Why it matters:** The photos never change between deploys, yet they are treated as if they might change every hour. That adds a server round trip to the banner photo for most visitors and wastes mobile data on repeat visits.
- **What to do:** Give every asset a version in its address (for example /assets/css/site.css?v=20261202 and kaaba-hero.v2.webp; the HTML is never cached so it always points at the current version), then serve /assets and /icons with Cache-Control "public, max-age=31536000, immutable". Add json and woff2 to the cached types. Until versioning exists, raise images to 30 days: they are replaced only by uploading a new file name.
- **What you gain:** Repeat visits open almost instantly and use almost no data; first visits stop paying an extra half second per picture when Cloudflare's copy has gone stale.
- **Effort:** M · **Needs your approval:** no

### A06-11 · Medium · Lead-capture scripts are on the wrong pages: the four service enquiry forms never load the code that saves an enquiry

- **Where:** /hotels, /flights, /group-tickets, /transport (forms); mf-enquiry.js and mf-attribution.js load only on 26 pages (/, 404, 19 /apply-visa, 3 /book, /plan, /track)
- **Evidence:** mf-enquiry.js wires gcHotelForm, gcFlightForm, gcGroupForm and gcTransportForm to write an enquiry. Those forms exist only on /hotels, /flights, /group-tickets and /transport, and those four pages load only main.js, group-c.js, group-g.js and group-e.js (inventory.json scripts; hotels/index.html lines 308-311). The 26 pages that do load mf-enquiry.js contain none of the four forms. mf-attribution.js, which records the ad campaign or click id "once, at boot", is also loaded on those 26 pages only, so a visitor who lands on any of the other 142 pages from an advert is not attributed. This borders the analytics and functional-test lanes; I report it because it is a script-loading fault.
  - `site:assets/js/mf-enquiry.js:92` — "{ form: 'gcHotelForm', wa: 'gcHotelWa', text: 'gcHotelResultText', service: 'hotels', dept: 'sales',"
  - `site:hotels/index.html:178` — "<form id="gcHotelForm" novalidate style="margin-top:14px">"
- **Today:** A visitor who fills the hotel, flight, group-ticket or transport form gets the WhatsApp hand-off, but nothing is saved for the sales desk, because the saving code is not on those pages. The home page, by contrast, downloads seven lead scripts it barely uses.
- **Why it matters:** If the visitor does not press send in WhatsApp the enquiry is lost, and campaign tracking only works for visitors whose first page happens to be one of 26.
- **What to do:** Decide which pages should save leads, then load the mf-* set (config, firebase, attribution, analytics, enquiry) on exactly those pages; load mf-attribution.js on every page. This changes what is written to the database, so the owner should approve it and it should be tested on the local copy first.
- **What you gain:** Enquiries from four service pages reach the sales desk even when the visitor abandons WhatsApp, and adverts can be credited for the leads they bring.
- **Effort:** S · **Needs your approval:** yes (decision)

### A06-12 · Low · CSS and JavaScript are compressed at the weakest setting (gzip level 1) and never with Brotli

- **Where:** nginx.conf (gzip on, no gzip_comp_level); /assets/css/site.css and all /assets/js/*.js
- **Evidence:** LIVE.md: HTML is served with Brotli (Cloudflare re-compresses it) but site.css and every script arrive as gzip. The live sizes match gzip level 1, the nginx default: site.css 11,274 bytes on the wire against 11,037 for gzip -1 of the same file. Measured with node zlib on the repo files: site.css is 8,613 bytes at gzip level 6 and 7,538 with Brotli 11; the stylesheet plus the eleven home-page scripts are 54,400 bytes at level 1, 48,512 at level 6 and 41,298 with Brotli 11.
  - `site:nginx.conf:50` — "gzip on;"
  - `evidence:LIVE.md:336` — "| `/assets/css/site.css` | 200 | 41612 | 11274 | gzip | public, max-age=86400 | HIT |"
- **Today:** nginx compresses text files with its default, fastest and weakest level, and Cloudflare passes that through unchanged for CSS and JavaScript.
- **Why it matters:** The stylesheet blocks first paint; it is 22% bigger on the wire than it needs to be with one extra line of configuration. A small gain, but free.
- **What to do:** Add `gzip_comp_level 6;` under `gzip on;` in nginx.conf. Better later: pre-compress with Brotli at build time, as the console repository already does for the Flutter app (docs/ARCHITECTURE.md, tool/build/precompress.mjs).
- **What you gain:** Slightly faster first paint on slow connections at no cost.
- **Effort:** S · **Needs your approval:** no

### A06-13 · Low · The six old addresses redirect through plain http first, adding a second hop

- **Where:** /umrah, /mavensfly, /about-mavensfly, /4-countries-tour, /baku-tour-azerbaijan-travel, /visa-assistancewith-mavensfly (nginx.conf lines 57-62)
- **Evidence:** LIVE.md routes table: each legacy address answers 301 with a Location that starts http://mavensflytravel.com/..., for example /umrah -> http://mavensflytravel.com/umrah-packages. The host table in the same file shows http:// is then redirected to https://, so a visitor on an old link makes three requests instead of two. Cause: nginx builds an absolute redirect from the scheme it sees behind the proxy (http).
  - `evidence:LIVE.md:144` — "| `/umrah` | 301 | http://mavensflytravel.com/umrah-packages |  | 170 | 170 | 227 | no-cache | DYNAMIC | NO |"
  - `site:nginx.conf:61` — "rewrite ^/umrah$ /umrah-packages permanent;"
- **Today:** Old links and bookmarks go https -> http -> https before the page starts loading.
- **Why it matters:** Each extra hop is a new connection on a phone, roughly half a second on slow mobile data, for visitors arriving from old links; the technical-SEO review covers the search side.
- **What to do:** Add `absolute_redirect off;` to the server block in nginx.conf (redirects then keep the visitor's https), or write the six rules as `return 301 https://mavensflytravel.com/...;`.
- **What you gain:** Visitors coming from old links and bookmarks reach the page one step sooner.
- **Effort:** S · **Needs your approval:** no

## What I recommend

### A06-09 · Medium · No page is cached at Cloudflare: every page view makes a round trip to the origin server

- **Where:** All 168 HTML pages (Cache-Control: no-cache, cf-cache-status: DYNAMIC)
- **Evidence:** LIVE.md routes table: all 167 pages that return 200 have Cache-Control no-cache and CF cache DYNAMIC. live.json: HTML first byte arrives 151-437 ms after the TLS handshake (median 175 ms) from the audit location in the United States, against 39-84 ms for files Cloudflare answers itself. The pages are identical for every visitor and set no cookie (home page response headers in LIVE.md), so they are safe to cache. Not measured: the same figures from Pakistan. They depend on where the Coolify server is, which is not recorded in either repository.
  - `evidence:LIVE.md:16` — "| `/` | 200 |  | br | 8043 | 31319 | 777 | no-cache | DYNAMIC | yes |"
  - `site:nginx.conf:46` — "# HTML (and sitemap/robots) is never cached."
- **Today:** Cloudflare passes every page request through to the nginx container and waits for it. This was chosen so that deploys show immediately.
- **Why it matters:** If the server is far from Pakistan, every page view by a Pakistani visitor pays that distance twice (there and back) before the first byte. It also means the site is down whenever the single container is down, although Cloudflare could keep serving pages.
- **What to do:** In Cloudflare add one Cache Rule for mavensflytravel.com HTML: eligible for cache, edge TTL 1-4 hours, browser TTL "respect origin" (so browsers still re-check), and purge the cache after each deploy (one API call or the dashboard button). Optionally enable "Always Online"/serve-stale. First look at A06-15 to see how slow first byte really is for Pakistani visitors.
- **What you gain:** Pages start loading sooner for visitors far from the server and stay available during a short server outage or redeploy.
- **Effort:** S · **Needs your approval:** yes (account)

### A06-10 · Medium · Scripts hold a second copy of page content and rewrite finished pages at load, on 31 pages

- **Where:** assets/js/main.js (PKGS, DETAIL, renderList, fillDetail) and assets/js/group-e.js (SERVICES, VISA_APPLY, geFillService, geFillApply): /umrah-packages, 3 /package/umrah-* pages, 8 /services/* pages, 19 /apply-visa/* pages
- **Evidence:** main.js and group-e.js contain the package, service and visa data again (names, prices, itineraries, image addresses) and write it into the page after load, including resetting the hero image address (dHeroImg, svHeroImg, avHeroImg). Checked in a real browser on the local copy for all 167 pages (script js_overwrite.cjs): on 160 pages the main content is identical with scripts on and off; the rewrite currently produces identical output on the package, service and apply-visa pages, and wrong output on /umrah-packages, /visas and /faqs (A06-05, A06-06). When I changed image file names in the HTML of the scratch copy, the scripts pointed the hero back at the old .jpg until I changed the names inside both scripts as well.
  - `site:assets/js/main.js:126` — "$('dLede').textContent=d.lede; $('dHeroImg').src=d.img;"
  - `site:assets/js/group-e.js:92` — "ge$('svHeroImg').src=s.img;"
- **Today:** Prices, package names and image addresses live in two places: the HTML file of each page and a data table inside the scripts. The scripts overwrite the page with their copy every time it opens.
- **Why it matters:** The two copies have already drifted apart on three pages. The next price change made only in the HTML will be silently replaced on screen by the old price from the script, while Google sees the new one. It will also undo the image fixes of A06-01 unless both places are edited.
- **What to do:** Treat the HTML as the only source of truth: remove the load-time calls to fillDetail, geFillService and geFillApply and the first renderList(), and keep only the code that reacts to taps (filters, form steps). Until then, any price or image change must be made in both the page and the script.
- **What you gain:** Removes the risk of a visitor seeing a different price from the one in the page file and from the one Google shows.
- **Effort:** M · **Needs your approval:** no

### A06-14 · Low · Scripts load as 4 to 12 separate non-deferred files; Tag Manager (115 KB) is the largest script on every page

- **Where:** All 168 pages (scripts at end of <body>); 26 pages load 11-12 files including mf-staging-config.js
- **Evidence:** inventory.json: 878 external script tags, none with defer or async; 142 pages load 4 files (81 KB raw, about 30 KB compressed), 26 pages load 11-12 files. group-g.js (trip planner) and group-c.js (four service forms) are loaded on all 168 pages but used on 1 and 4. Coverage measured on the local copy (script coverage.cjs): 42-51% of first-party script and 27-44% of site.css is used at load, depending on the page. Lighthouse (live, phone, 28 runs): Google Tag Manager is 115 KB compressed, more than all first-party script together, and uses 108-208 ms of main-thread time on the slowed processor (blocking time median 62 ms, max 105 ms); 67% of it is unused at load. My before/after test: a private copy of the site with the fix applied (in the audit scratch folder, nothing published), served by the same nginx setup over HTTP/2, Lighthouse 12.8.2 phone preset with applied slow-4G throttling (1.47 Mbps, 562 ms added per request, processor slowed 4x), Tag Manager blocked, median of 3 runs. Lab numbers, not real visitors. Adding defer to the first-party scripts: LCP 3.8 to 3.3 s on / (11 scripts), no change on /umrah-packages.
  - `site:index.html:527` — "<script src="/assets/js/mf-staging-config.js"></script>"
  - `evidence:LIGHTHOUSE.md:82` — "Third parties: Google Tag Manager 115 KB, main thread 119 ms; Google Fonts 75 KB, main thread 6 ms; Cloudflare 10 KB, main thread 25 ms"
- **Today:** The scripts are small and sit at the end of the page, which is fine. They are, however, fetched at normal priority alongside the banner photo, and Tag Manager starts downloading from the first line of the page.
- **Why it matters:** This is not broken: blocking time is low on every tested page. It is listed because it is cheap to tidy and because Tag Manager is the single largest script a phone downloads.
- **What to do:** Add `defer` to every first-party <script src> (order is preserved). Later merge them into one file per page type. Ask the analytics specialist whether Tag Manager can start after the page has painted; that trades a little bandwidth for possibly missing very short visits, so it is the owner's call.
- **What you gain:** A little more bandwidth for the banner photo on the pages with the most scripts; cleaner pages to maintain.
- **Effort:** S · **Needs your approval:** no

## Opportunities

### A06-16 · Enhancement · Make the next page instant: prefetch on touch, and give the "installed app" a small offline cache

- **Where:** All pages (navigation between pages); manifest.json / "Get the app" sheet
- **Evidence:** No page has a preload, prefetch or speculation rule (inventory.json preloads: none). LIVE.md: /sw.js and /service-worker.js return 404, yet every page offers "Install the app" with a web manifest (display: standalone). Navigation between pages is a full page load each time; assets are shared, so the cost is mainly the HTML round trip (A06-09).
  - `site:index.html:14` — "<link rel="manifest" href="/manifest.json">"
  - `site:index.html:119` — "<a href="#" data-open-install>Install the app ↓</a>"
- **Today:** Tapping a link starts the next page from zero. The installed "app" is a home-screen shortcut to the website with nothing stored on the phone.
- **Why it matters:** Visitors typically open several pages (list, package, booking). On patchy mobile data each step is a fresh wait, and the installed app shows nothing at all without a connection.
- **What to do:** Step 1 (small): add one <script type="speculationrules"> block that prefetches same-site links when the visitor touches them (prefetch only, so no analytics or scripts run early). Step 2 (later): a small service worker that keeps the stylesheet, scripts, fonts and logo on the phone and shows a "call or WhatsApp us" page when offline; pages themselves stay network-first so prices are never stale.
- **What you gain:** Moving from the list to a package to the booking form feels immediate; the installed app keeps working on a bad connection.
- **Effort:** M · **Needs your approval:** no

## Needs information only you have

### A06-15 · Medium · Real-visitor speed data exists in Cloudflare but has not been read; the server location is unknown

- **Where:** Cloudflare Web Analytics for mavensflytravel.com; Coolify server
- **Evidence:** The live HTML fetched with browser headers on 2 December 2026 ($ curl -s --compressed -H "Accept: text/html" https://mavensflytravel.com/) contains a Cloudflare Web Analytics beacon script (static.cloudflareinsights.com/beacon.min.js) that is not in the repository, and lighthouse-raw/home-mobile-2.json shows the page posting to /cdn-cgi/rum. So Cloudflare is recording Core Web Vitals from real visitors. Chrome field data (CrUX) could not be retrieved (LIGHTHOUSE.md), and no Cloudflare or Coolify dashboard is connected. Neither repository records where the Coolify server is hosted.
  - `evidence:LIGHTHOUSE.md:5` — "Field data (Chrome UX Report) could not be retrieved."
- **Today:** Every speed figure in this audit is a laboratory figure. The real numbers for Pakistani visitors on their own phones are sitting in the Cloudflare dashboard.
- **Why it matters:** Lab tests rank the causes; only field data says how big the problem is for real customers and whether a fix worked. Interaction speed (INP) can only be measured from real visitors.
- **What to do:** Owner: open Cloudflare dashboard -> Analytics & Logs -> Web Analytics -> mavensflytravel.com -> Core Web Vitals, filter to Pakistan and mobile, and share LCP, INP and CLS (75th percentile, last 30 days) by page. Also tell us the provider and city of the Coolify server.
- **What you gain:** Decisions are made on what real customers experience, and each fix can be confirmed afterwards.
- **Effort:** S · **Needs your approval:** yes (account)

## What I could not check, and what you would need to provide

- Real-visitor (field) Core Web Vitals: no CrUX data and no access to the Cloudflare dashboard, which is collecting them
- INP: cannot be measured in a lab; I report Total Blocking Time and a lab tap test instead
- Speed from inside Pakistan on a real mid-range Android phone: all tests ran from a US cloud container with emulated phone and network
- Where the Coolify origin server is and how Cloudflare is configured (plan, cache rules, browser cache TTL, HTTP/3, Early Hints): no dashboard access
- The cost of Tag Manager with analytics hits flowing: hit endpoints were blocked in the live runs and Tag Manager itself was blocked in my local runs, as the audit rules require
- Repeat-visit timings and behaviour over a real deploy
- The staff console (Flutter) and the old Flutter storefront: outside this charter

## Questions for you

- Can you open Cloudflare -> Analytics & Logs -> Web Analytics -> Core Web Vitals for mavensflytravel.com and share the LCP, INP and CLS figures for Pakistan on mobile (last 30 days)? That is the only real-visitor speed data.
- Where is the Coolify server hosted (provider and city)? It decides how much caching pages at Cloudflare would help Pakistani visitors.
- If pages were cached at Cloudflare, is it acceptable for a price change to take up to an hour to appear, or must every deploy show instantly (then we add an automatic purge)?
- Do you have the logo as a vector file (SVG, AI or PDF) from the designer?
- Do you have the original high-resolution photos, especially the Kaaba banner (Pexels photo 34246980) and the office photo?
- Should the three Umrah cards on /umrah-packages show a "Book now" button? It is in the page file but the script removes it.
- Should enquiries from the hotel, flight, group-ticket and transport forms be saved for the sales desk, as the code intends, or stay WhatsApp-only?
