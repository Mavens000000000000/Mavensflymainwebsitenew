# MavensFLY — complete website inventory

Part 2 of the audit brief: everything that exists on the public website, counted from the files and from the live server on 2 December 2026. Source data: `docs/enterprise-audit/evidence/` (the per-URL table with every title, heading and link count is `evidence/INVENTORY.md`).

## 1. Totals

| What | Count |
|---|---|
| HTML files in the site | 174 |
| Real pages | 168 |
| Legacy redirect stubs (old addresses that forward) | 6 |
| Page families (templates) | 25 |
| URLs in `sitemap.xml` | 133 |
| Real pages missing from the sitemap | 35 |
| Pages no other page links to | 39 |
| Distinct forms | 13 |
| WhatsApp links (all pages) | 1098 |
| Phone links (all pages) | 388 |
| JavaScript files | 15 |
| Stylesheets | 1 |
| Image files | 21 |
| `<img>` elements across all pages | 724 |
| Pages opened in a real browser at phone and desktop width | 168 |
| Live URLs checked on the production server | 174 pages, 40 assets, 45 address variants |

## 2. Every public URL, by family

| Family | Pages | In sitemap | Not linked from any page | Median words | Structured data types |
|---|---|---|---|---|---|
| Home | 1 | 1 | 0 | 1033 | Question, TravelAgency, WebSite, PostalAddress, Offer, FAQPage |
| Umrah packages hub | 1 | 1 | 0 | 488 | ListItem, Question, TravelAgency, WebSite, PostalAddress, BreadcrumbList |
| Umrah by duration / type | 8 | 8 | 0 | 460 | ListItem, Question, TravelAgency, WebSite, PostalAddress, BreadcrumbList |
| Umrah by departure city | 12 | 12 | 0 | 788 | ListItem, City, Question, TravelAgency, WebSite, PostalAddress |
| Package detail | 10 | 10 | 0 | 522 | ListItem, Question, TravelAgency, WebSite, PostalAddress, BreadcrumbList |
| Booking form | 3 | 0 | 0 | 641 | ListItem, TravelAgency, WebSite, PostalAddress, BreadcrumbList, Offer |
| Hajj | 1 | 1 | 0 | 1283 | ListItem, Question, TravelAgency, WebSite, PostalAddress, BreadcrumbList |
| Ramadan campaign | 2 | 2 | 0 | 932 | ListItem, Question, TravelAgency, WebSite, PostalAddress, BreadcrumbList |
| Umrah cost / visa help | 2 | 2 | 2 | 660 | ListItem, Question, TravelAgency, WebSite, PostalAddress, BreadcrumbList |
| Visa hub | 1 | 1 | 0 | 409 | ListItem, TravelAgency, WebSite, PostalAddress, BreadcrumbList, Offer |
| Visa country page | 20 | 20 | 13 | 519 | ListItem, Service, Question, TravelAgency, WebSite, PostalAddress |
| Visa application form | 19 | 0 | 19 | 621 | WebSite, TravelAgency, PostalAddress, Offer |
| Tours hub | 1 | 1 | 0 | 719 | ListItem, Question, TravelAgency, WebSite, PostalAddress, BreadcrumbList |
| Destinations hub | 1 | 1 | 0 | 562 | ListItem, TravelAgency, WebSite, PostalAddress, BreadcrumbList, Offer |
| Destination page | 20 | 20 | 0 | 487 | ListItem, TouristDestination, TravelAgency, WebSite, PostalAddress, BreadcrumbList |
| Guides hub | 1 | 1 | 0 | 570 | ListItem, TravelAgency, WebSite, PostalAddress, BreadcrumbList, Offer |
| Guide article | 26 | 26 | 0 | 301 | ListItem, TravelAgency, WebSite, PostalAddress, BreadcrumbList, Article |
| City agency page | 12 | 12 | 0 | 439 | ListItem, City, Question, TravelAgency, WebSite, PostalAddress |
| Service enquiry page | 4 | 4 | 0 | 530 | ListItem, TravelAgency, WebSite, PostalAddress, BreadcrumbList, Offer |
| Services hub | 1 | 0 | 0 | 632 | WebSite, TravelAgency, PostalAddress, Offer |
| Service detail | 8 | 0 | 0 | 194 | WebSite, TravelAgency, PostalAddress, Offer |
| Company | 5 | 4 | 2 | 190 | ListItem, TravelAgency, WebSite, PostalAddress, BreadcrumbList, Offer |
| Customer tools | 4 | 2 | 2 | 454 | WebSite, TravelAgency, PostalAddress, Offer, ListItem, BreadcrumbList |
| Policies | 4 | 4 | 0 | 341 | ListItem, TravelAgency, WebSite, PostalAddress, BreadcrumbList, Offer |
| Not-found page | 1 | 0 | 1 | 51 | none |

**Home (1)** — `/`

**Umrah packages hub (1)** — `/umrah-packages`

**Umrah by duration / type (8)** — `/umrah-packages/10-days-umrah`, `/umrah-packages/14-days-umrah`, `/umrah-packages/15-days-umrah`, `/umrah-packages/21-days-umrah`, `/umrah-packages/5-days-umrah`, `/umrah-packages/7-days-umrah`, `/umrah-packages/family-umrah`, `/umrah-packages/short-umrah-packages`

**Umrah by departure city (12)** — `/umrah-packages/bahawalpur`, `/umrah-packages/faisalabad`, `/umrah-packages/gujranwala`, `/umrah-packages/islamabad`, `/umrah-packages/karachi`, `/umrah-packages/lahore`, `/umrah-packages/multan`, `/umrah-packages/peshawar`, `/umrah-packages/quetta`, `/umrah-packages/rawalpindi`, `/umrah-packages/sargodha`, `/umrah-packages/sialkot`

**Package detail (10)** — `/package/4-countries-tour`, `/package/baku-tour`, `/package/dubai-tour`, `/package/malaysia-tour`, `/package/maldives-honeymoon`, `/package/thailand-tour`, `/package/turkey-tour`, `/package/umrah-economy-15`, `/package/umrah-executive-10`, `/package/umrah-vip-7`

**Booking form (3)** — `/book/umrah-economy-15`, `/book/umrah-executive-10`, `/book/umrah-vip-7`

**Hajj (1)** — `/hajj-packages`

**Ramadan campaign (2)** — `/ramadan-offer`, `/ramadan-umrah-packages-2027`

**Umrah cost / visa help (2)** — `/umrah-cost-from-pakistan`, `/umrah-visa-assistance`

**Visa hub (1)** — `/visas`

**Visa country page (20)** — `/visas/azerbaijan`, `/visas/canada`, `/visas/china`, `/visas/egypt`, `/visas/france`, `/visas/germany`, `/visas/greece`, `/visas/indonesia`, `/visas/italy`, `/visas/malaysia`, `/visas/qatar`, `/visas/saudi-arabia-umrah`, `/visas/schengen`, `/visas/singapore`, `/visas/spain`, `/visas/thailand`, `/visas/turkey`, `/visas/uae`, `/visas/united-kingdom`, `/visas/united-states`

**Visa application form (19)** — `/apply-visa/azerbaijan`, `/apply-visa/cambodia`, `/apply-visa/canada`, `/apply-visa/china`, `/apply-visa/egypt`, `/apply-visa/indonesia`, `/apply-visa/malaysia`, `/apply-visa/oman`, `/apply-visa/qatar`, `/apply-visa/saudi-arabia-umrah`, `/apply-visa/schengen`, `/apply-visa/singapore`, `/apply-visa/sri-lanka`, `/apply-visa/thailand`, `/apply-visa/turkey`, `/apply-visa/uae`, `/apply-visa/united-kingdom`, `/apply-visa/united-states`, `/apply-visa/vietnam`

**Tours hub (1)** — `/tours`

**Destinations hub (1)** — `/destinations`

**Destination page (20)** — `/destinations/abu-dhabi`, `/destinations/baku`, `/destinations/bangkok`, `/destinations/cairo`, `/destinations/cappadocia`, `/destinations/doha`, `/destinations/dubai`, `/destinations/istanbul`, `/destinations/jeddah`, `/destinations/kuala-lumpur`, `/destinations/langkawi`, `/destinations/london`, `/destinations/madinah`, `/destinations/makkah`, `/destinations/maldives`, `/destinations/paris`, `/destinations/phuket`, `/destinations/singapore`, `/destinations/switzerland`, `/destinations/taif`

**Guides hub (1)** — `/guides`

**Guide article (26)** — `/guides/best-time-for-tawaf`, `/guides/best-time-for-umrah`, `/guides/carrying-zamzam-home`, `/guides/common-umrah-mistakes`, `/guides/first-international-trip`, `/guides/forty-prayers-in-madinah`, `/guides/halal-travel-tips`, `/guides/haramain-train-makkah-madinah`, `/guides/how-to-perform-umrah`, `/guides/ihram-guide`, `/guides/luggage-and-baggage-allowance`, `/guides/makkah-hotel-distance-explained`, `/guides/money-and-payments-in-saudi`, `/guides/nusuk-app-guide`, `/guides/rawdah-permit`, `/guides/staying-connected-in-saudi`, `/guides/travel-insurance-why`, `/guides/umrah-budget-breakdown`, `/guides/umrah-for-women`, `/guides/umrah-health-and-vaccinations`, `/guides/umrah-in-ramadan`, `/guides/umrah-packing-checklist`, `/guides/umrah-visa-requirements-pakistan`, `/guides/umrah-with-family`, `/guides/ziyarat-madinah`, `/guides/ziyarat-makkah`

**City agency page (12)** — `/travel-agency-in-bahawalpur`, `/travel-agency-in-faisalabad`, `/travel-agency-in-gujranwala`, `/travel-agency-in-islamabad`, `/travel-agency-in-karachi`, `/travel-agency-in-lahore`, `/travel-agency-in-multan`, `/travel-agency-in-peshawar`, `/travel-agency-in-quetta`, `/travel-agency-in-rawalpindi`, `/travel-agency-in-sargodha`, `/travel-agency-in-sialkot`

**Service enquiry page (4)** — `/flights`, `/group-tickets`, `/hotels`, `/transport`

**Services hub (1)** — `/services`

**Service detail (8)** — `/services/flights-group-tickets`, `/services/hotels`, `/services/international-tours`, `/services/ramadan-umrah-2027`, `/services/transport`, `/services/umrah-packages`, `/services/umrah-visa-assistance`, `/services/visit-visas`

**Company (5)** — `/about`, `/contact`, `/faqs`, `/news`, `/reviews`

**Customer tools (4)** — `/account`, `/plan`, `/track`, `/travel-assistant`

**Policies (4)** — `/info/payment-methods`, `/info/privacy-policy`, `/info/refund-policy`, `/info/terms-and-conditions`

**Not-found page (1)** — `/404.html`

**Legacy redirect stubs (6)** — `/4-countries-tour`, `/about-mavensfly`, `/baku-tour-azerbaijan-travel`, `/mavensfly`, `/umrah`, `/visa-assistancewith-mavensfly`. On the live server these answer with a 301 redirect (`evidence/LIVE.md`).

## 3. Navigation items

**Header (home page), 11 distinct links:** MavensFLY Travel & Tours to `/`; Umrah Packages to `/umrah-packages`; Visas to `/visas`; Track to `/track`; FAQ to `/faqs`; Contact to `/contact`; Enquire to `https://wa.me/923257359610`; Install the app to `#`; WhatsApp Enquiry to `https://wa.me/923257359610`; Home to `/`; Packages to `/umrah-packages`

**Footer (home page), 10 distinct links:** Umrah Packages to `/umrah-packages`; Visas to `/visas`; Track to `/track`; FAQ to `/faqs`; Contact to `/contact`; Umrah Visas to `/visas/saudi-arabia-umrah`; Visit Visas to `/visas`; +92 325 7359610 to `tel:+923257359610`; WhatsApp to `https://wa.me/923257359610`; Get the app to `#`

**Bottom bar on phones:** Home to `/`; Packages to `/umrah-packages`; Track to `/track`; Contact to `/contact`

The header and footer of the home page link to 7 of the 168 real pages. The same header and footer are repeated on every page.

## 4. Every form

| Form | On how many pages | Example page | Fields | Buttons |
|---|---|---|---|---|
| `#sheetForm` | 168 | `/` | s-service, s-duration, s-city | Check options → |
| `#avForm` | 19 | `/apply-visa/azerbaijan` | avTier, avTrav, avEmail, avWa, avDoc0, avDoc1, avDoc2, avWaDocs, avReceipt | Continue →; ← Back; Continue →; Decide with our team (recommended) Submit now — we confirm the exact fee on WhatsApp and |
| `#bookForm` | 3 | `/book/umrah-economy-15` | bkPkg, bkDateFrom, bkDateTo, bkTravN, bkEmail, bkWa, bkPhoto, bkPass, bkCnic, bkReceipt | Continue →; Send documents on WhatsApp instead; ← Back; Continue →; Bank transfer Transfer to any account below and atta |
| `#enquiryForm` | 1 | `/` | service, duration, city | Check options → |
| `#acForm` | 1 | `/account` | acEmail, acPass | Sign in; Create account; Sign In →; Forgot password? Send reset link |
| `#contactForm` | 1 | `/contact` | cName, cPhone, cMsg | Send on WhatsApp → |
| `#gcFlightForm` | 1 | `/flights` | gcFlightFrom, gcFlightTo, gcFlightDate, gcFlightPax, gcFlightWa | Return; One-way; Check fares → |
| `#gcGroupForm` | 1 | `/group-tickets` | gcGroupRoute, gcGroupDate, gcGroupPax, gcGroupWa | Quote the block → |
| `#gcHotelForm` | 1 | `/hotels` | gcHotelCity, gcHotelBand, gcHotelDate, gcHotelNights, gcHotelWa | Check hotel options → |
| `#gpPlanForm` | 1 | `/plan` | gpName, gpWa, gpNotes | Umrah Visa, flights, hotels & Ziyarat; International Tour Baku, Türkiye, Dubai, Europe…; Flights Only Best fares on your |
| `#trackForm` | 1 | `/track` | trRef | Check status → |
| `#gcTransportForm` | 1 | `/transport` | gcTransportRoute, gcTransportVehicle, gcTransportDate, gcTransportPax, gcTransportWa | Get a transfer quote → |
| `#visaForm` | 1 | `/visas/saudi-arabia-umrah` | vWa, vType, vPass, vWaDocs, vReceipt | Continue →; ← Back; Continue →; Bank transfer Transfer to any account below and attach the receipt — verified by our tea |

`*` marks a field the browser treats as required. What each form does with the data is described in the CRO, analytics and QC reports.

## 5. Calls to action

| Button text | Kind | Times it appears across the site |
|---|---|---|
| Continue on WhatsApp → | whatsapp | 173 |
| Check options → | button | 169 |
| Enquire | whatsapp | 168 |
| Continue → | button | 50 |
| ← Back | button | 50 |
| Enquire on WhatsApp → | whatsapp | 30 |
| Ask our travel assistant → | whatsapp | 26 |
| See all visit visas → | internal | 20 |
| Apply on WhatsApp → | whatsapp | 20 |
| Track this application → | internal | 20 |
| All tours → | internal | 20 |
| Plan on WhatsApp → | whatsapp | 20 |
| All 19 countries → | internal | 19 |
| Chat with the visa team → | whatsapp | 19 |
| Submit Application → | button | 19 |
| See all packages → | internal | 15 |
| View Economy package → | internal | 13 |
| View Executive package → | internal | 13 |
| View VIP package → | internal | 13 |
| Get a quote on WhatsApp → | whatsapp | 12 |
| View all Umrah packages → | internal | 9 |
| See all services → | internal | 8 |
| Apply now on WhatsApp → | whatsapp | 8 |
| WhatsApp us → | whatsapp | 7 |
| View tour → | internal | 7 |
| Enquire → | whatsapp | 7 |
| Back to home | internal | 6 |
| Kuala Lumpur guide → | internal | 6 |
| Book this package → | internal | 6 |
| WhatsApp enquiry | whatsapp | 6 |
| Dubai guide → | internal | 6 |
| Bangkok guide → | internal | 5 |
| Istanbul guide → | internal | 5 |
| Baku guide → | internal | 4 |
| Makkah guide → | internal | 4 |
| Langkawi guide → | internal | 4 |
| Phuket guide → | internal | 4 |
| View Economy Umrah → | internal | 4 |
| Chat with us now | whatsapp | 3 |
| Send documents on WhatsApp instead | button | 3 |

WhatsApp links: {'plain chat link': 875, 'with a pre-written message': 223}. Every WhatsApp link goes to the same number.

Pages whose main content has no WhatsApp or phone link and no form of its own: 2 — `/faqs`, `/umrah-packages`

## 6. Integrations, API connections and backend dependencies

| Integration | Where it is wired | Evidence |
|---|---|---|
| Google Tag Manager | 168 of 168 pages, container GTM-55QKTLFW | `<noscript>` iframe and loader in each page `<head>` |
| Firebase lead and booking wiring (`mf-*.js`) | 26 of 168 pages | `mf-staging-config.js` on 26, `mf-production-config.js` on 26, `mf-config.js` on 26, `mf-firebase.js` on 26, `mf-attribution.js` on 26, `mf-analytics.js` on 26, `mf-enquiry.js` on 26, `mf-visa.js` on 19, `mf-booking.js` on 3, `mf-plan.js` on 1, `mf-track.js` on 1 |
| Firestore (production project) | written by the booking, visa, plan and WhatsApp-intent flows on the live host only | `assets/js/mf-production-config.js`, `mf-firebase.js` |
| Tracking API | `GET https://api.mavensflytravel.com/trackRequest`, read-only, used by `/track` | `assets/js/mf-config.js`, `mf-track.js` |
| WhatsApp | click-to-chat links to one number | all pages |
| Google Fonts | Montserrat and Nunito stylesheet from `fonts.googleapis.com` | every page `<head>` |
| Staff console | separate Flutter app on `admin.mavensflytravel.com`; `/admin` on the public site redirects there | `nginx.conf` |
| Hosting | `nginx:alpine` container on Coolify, behind Cloudflare | `Dockerfile`, `nginx.conf`, live response headers |

| Script | Pages that load it | Size |
|---|---|---|
| `/assets/js/main.js` | 168 | 39,341 bytes |
| `/assets/js/group-c.js` | 168 | 3,557 bytes |
| `/assets/js/group-g.js` | 168 | 4,792 bytes |
| `/assets/js/group-e.js` | 168 | 33,431 bytes |
| `/assets/js/mf-staging-config.js` | 26 | 1,689 bytes |
| `/assets/js/mf-production-config.js` | 26 | 2,201 bytes |
| `/assets/js/mf-config.js` | 26 | 7,074 bytes |
| `/assets/js/mf-firebase.js` | 26 | 5,520 bytes |
| `/assets/js/mf-attribution.js` | 26 | 7,719 bytes |
| `/assets/js/mf-analytics.js` | 26 | 1,510 bytes |
| `/assets/js/mf-enquiry.js` | 26 | 6,794 bytes |
| `/assets/js/mf-visa.js` | 19 | 8,534 bytes |
| `/assets/js/mf-booking.js` | 3 | 10,717 bytes |
| `/assets/js/mf-plan.js` | 1 | 5,197 bytes |
| `/assets/js/mf-track.js` | 1 | 10,868 bytes |

## 7. Mobile layout facts (390 px wide phone)

| Family | Pages | Wider than the screen | Median length (screens) | Median tap targets under 44 px | Pages with text under 12 px |
|---|---|---|---|---|---|
| Home | 1 | 0 | 15.2 | 34 | 1 |
| Umrah packages hub | 1 | 0 | 10.5 | 25 | 1 |
| Umrah by duration / type | 8 | 0 | 5.1 | 17 | 8 |
| Umrah by departure city | 12 | 0 | 9.8 | 20 | 12 |
| Package detail | 10 | 0 | 6.6 | 16 | 10 |
| Booking form | 3 | 0 | 4.5 | 20 | 3 |
| Hajj | 1 | 0 | 7.3 | 16 | 1 |
| Ramadan campaign | 2 | 0 | 9.3 | 20 | 2 |
| Umrah cost / visa help | 2 | 0 | 7 | 17 | 2 |
| Visa hub | 1 | 0 | 11.7 | 16 | 1 |
| Visa country page | 20 | 0 | 5.8 | 16 | 20 |
| Visa application form | 19 | 0 | 4 | 20 | 19 |
| Tours hub | 1 | 0 | 10.2 | 16 | 1 |
| Destinations hub | 1 | 0 | 14.5 | 17 | 1 |
| Destination page | 20 | 0 | 6.2 | 20 | 20 |
| Guides hub | 1 | 0 | 15.5 | 16 | 1 |
| Guide article | 26 | 0 | 5.2 | 16 | 26 |
| City agency page | 12 | 0 | 6.3 | 18 | 12 |
| Service enquiry page | 4 | 0 | 6.1 | 21 | 4 |
| Services hub | 1 | 0 | 10.2 | 24 | 1 |
| Service detail | 8 | 0 | 3.4 | 16 | 8 |
| Company | 5 | 0 | 3.9 | 19 | 5 |
| Customer tools | 4 | 0 | 5.5 | 17 | 4 |
| Policies | 4 | 0 | 5.2 | 16 | 4 |

No page is wider than the screen at 390, 768 or 1440 px. Tablet (768 px) screenshots exist for 43 key templates.

## 8. SEO configuration

| Setting | State |
|---|---|
| Title on every real page | 168 of 168; duplicates: 0 |
| Meta description | 168 of 168; duplicate groups: 2 |
| Canonical tag | missing on 1; pointing elsewhere on 0 |
| Exactly one H1 | pages with none: 0; with several: 0 |
| `noindex` pages | 7 (the six redirect stubs and the 404 page) |
| Structured data | present on 167 of 168 pages; parse errors: 0 |
| Structured data types (pages) | TravelAgency (167), WebSite (167), PostalAddress (167), Offer (167), ListItem (137), BreadcrumbList (137), Question (83), FAQPage (83), Answer (83), Article (26), Organization (26), City (24), Brand (22), Product (22), Service (20), Country (20), TouristDestination (20), TouristTrip (7), AggregateOffer (2), ItemList (1) |
| Social tags with a double-escaped `&amp;` | 64 pages |
| Sitemap | 133 URLs; 35 real pages not listed |
| robots.txt | allows all crawlers except `/admin`; names AI retrieval crawlers as allowed and training-only crawlers as blocked; live copy equals the file |
| Language | `lang` values used: {'en': 168}; no `hreflang` |
| Near-duplicate page pairs (half or more of the text shared) | 179 |
| Pages under 200 words | 14 |

## 9. Rendering method

All 168 real pages are complete static HTML files served directly by nginx (pre-rendered by construction; no server-side rendering and no client-side routing). JavaScript adds behaviour on top.

- Pages where scripts add more than 40 words that are not in the HTML: 1 — `/visas` (409 in file, 780 rendered)
- Pages where more than 30% of the text in the HTML is hidden until the visitor opens something: 30 — e.g. `/faqs` (1394 in file, 811 visible), `/hajj-packages` (1283 in file, 713 visible), `/apply-visa/schengen` (686 in file, 178 visible), `/apply-visa/united-kingdom` (656 in file, 172 visible), `/apply-visa/canada` (643 in file, 162 visible), `/apply-visa/united-states` (650 in file, 170 visible), `/apply-visa/saudi-arabia-umrah` (671 in file, 192 visible), `/apply-visa/uae` (732 in file, 254 visible)

## 10. Design components

`assets/css/site.css` defines 195 class names. 173 are used in page HTML, 20 only by scripts, and 2 by nothing.

| Component class | Pages that use it |
|---|---|
| `.btn-primary` | 168 |
| `.sheet-close` | 168 |
| `.header-cta` | 168 |
| `.site` | 168 |
| `.btn` | 168 |
| `.foot-bottom` | 168 |
| `.hero-bg` | 168 |
| `.header-in` | 168 |
| `.sheet` | 168 |
| `.burger` | 168 |
| `.sheet-handle` | 168 |
| `.fab` | 168 |
| `.mobile-nav` | 168 |
| `.sheet-sub` | 168 |
| `.lede` | 168 |
| `.field` | 168 |
| `.hero-scrim` | 168 |
| `.spacer` | 168 |
| `.sheet-result` | 168 |
| `.container` | 168 |
| `.page` | 168 |
| `.tab-pill` | 168 |
| `.install-steps` | 168 |
| `.page-active` | 168 |
| `.sheet-backdrop` | 168 |
| `.foot-credits` | 168 |
| `.row` | 168 |
| `.tabbar` | 168 |
| `.topbar` | 168 |
| `.btn-outline` | 168 |
| `.foot-grid` | 168 |
| `.hero-in` | 168 |
| `.logo` | 168 |
| `.main` | 168 |
| `.reg` | 168 |
| `.page-hero` | 167 |
| `.crumb` | 167 |
| `.live-url` | 166 |
| `.hero-facts` | 153 |
| `.num` | 107 |
| `.hero-credit` | 96 |
| `.price` | 90 |
| `.faq` | 74 |
| `.summary` | 73 |
| `.cell` | 73 |
| `.eyebrow` | 69 |
| `.side-card` | 59 |
| `.detail-grid` | 58 |
| `.fine` | 57 |
| `.fee-table` | 47 |
| `.active` | 43 |
| `.pkg-note` | 41 |
| `.price-note` | 41 |
| `.price-row` | 41 |
| `.card` | 41 |
| `.card-body` | 41 |
| `.fact` | 40 |
| `.list-grid` | 38 |
| `.show` | 33 |
| `.err` | 31 |

Design tokens (CSS custom properties) defined: 47. Font sizes actually rendered across the site: see `evidence/SWEEP.md`, "Design language".

## 11. Orphans, duplicates, broken routes, missing metadata, incomplete content

- **Pages no page links to (39):** `/404.html`, `/account`, `/apply-visa/azerbaijan`, `/apply-visa/cambodia`, `/apply-visa/canada`, `/apply-visa/china`, `/apply-visa/egypt`, `/apply-visa/indonesia`, `/apply-visa/malaysia`, `/apply-visa/oman`, `/apply-visa/qatar`, `/apply-visa/saudi-arabia-umrah`, `/apply-visa/schengen`, `/apply-visa/singapore`, `/apply-visa/sri-lanka`, `/apply-visa/thailand`, `/apply-visa/turkey`, `/apply-visa/uae`, `/apply-visa/united-kingdom`, `/apply-visa/united-states`, `/apply-visa/vietnam`, `/news`, `/reviews`, `/travel-assistant`, `/umrah-cost-from-pakistan`, `/umrah-visa-assistance`, `/visas/azerbaijan`, `/visas/canada`, `/visas/china`, `/visas/egypt`, `/visas/indonesia`, `/visas/malaysia`, `/visas/qatar`, `/visas/singapore`, `/visas/thailand`, `/visas/turkey`, `/visas/uae`, `/visas/united-kingdom`, `/visas/united-states`
- **Real pages missing from the sitemap (35):** `/404.html`, `/account`, `/apply-visa/azerbaijan`, `/apply-visa/cambodia`, `/apply-visa/canada`, `/apply-visa/china`, `/apply-visa/egypt`, `/apply-visa/indonesia`, `/apply-visa/malaysia`, `/apply-visa/oman`, `/apply-visa/qatar`, `/apply-visa/saudi-arabia-umrah`, `/apply-visa/schengen`, `/apply-visa/singapore`, `/apply-visa/sri-lanka`, `/apply-visa/thailand`, `/apply-visa/turkey`, `/apply-visa/uae`, `/apply-visa/united-kingdom`, `/apply-visa/united-states`, `/apply-visa/vietnam`, `/book/umrah-economy-15`, `/book/umrah-executive-10`, `/book/umrah-vip-7`, `/news`, `/services`, `/services/flights-group-tickets`, `/services/hotels`, `/services/international-tours`, `/services/ramadan-umrah-2027`, `/services/transport`, `/services/umrah-packages`, `/services/umrah-visa-assistance`, `/services/visit-visas`, `/track`
- **Broken internal links:** 0. **Broken image, script or stylesheet references:** 0. **In-page links to a missing anchor:** 0.
- **Live pages not answering 200:** 0.
- **Missing titles / descriptions / canonicals:** 0 / 0 / 1 (the 404 page has no canonical, which is correct).
- **Duplicate descriptions:** `/apply-visa/cambodia`, `/apply-visa/malaysia`, `/apply-visa/vietnam`; `/apply-visa/egypt`, `/apply-visa/oman`
- **Duplicate H1:** `/book/umrah-economy-15`, `/book/umrah-executive-10`, `/book/umrah-vip-7`
- **Thin pages (under 200 words):** `/404.html` (51), `/account` (75), `/reviews` (79), `/news` (126), `/track` (146), `/services/visit-visas` (172), `/services/ramadan-umrah-2027` (187), `/services/hotels` (188), `/contact` (190), `/services/flights-group-tickets` (193), `/services/transport` (194), `/services/umrah-packages` (198), `/guides/ziyarat-madinah` (198), `/guides/travel-insurance-why` (198)
- **Near-duplicate pairs (179), the closest:** `/book/umrah-economy-15` and `/book/umrah-executive-10` (94% shared); `/book/umrah-economy-15` and `/book/umrah-vip-7` (94% shared); `/book/umrah-executive-10` and `/book/umrah-vip-7` (94% shared); `/umrah-packages/5-days-umrah` and `/umrah-packages/7-days-umrah` (83% shared); `/apply-visa/sri-lanka` and `/apply-visa/vietnam` (75% shared); `/apply-visa/cambodia` and `/apply-visa/oman` (74% shared); `/apply-visa/cambodia` and `/apply-visa/sri-lanka` (74% shared); `/apply-visa/cambodia` and `/apply-visa/vietnam` (74% shared); `/apply-visa/oman` and `/apply-visa/sri-lanka` (69% shared); `/apply-visa/malaysia` and `/apply-visa/qatar` (69% shared); `/apply-visa/egypt` and `/apply-visa/thailand` (69% shared); `/apply-visa/oman` and `/apply-visa/vietnam` (69% shared)
- **Asset files nothing references:** `/favicon.png`, `/icons/Icon-192.png`, `/icons/Icon-512.png`, `/icons/Icon-maskable-192.png`, `/icons/Icon-maskable-512.png`, `/og-image.png` (icons and the share image are referenced from `manifest.json` and meta tags, which this check does not follow).
