#!/usr/bin/env python3
"""Write the 20 specialist charters (plus the QC flow tester) for the audit.

Usage: python3 tool/enterprise_audit/make_charters.py <shots_dir> <scratch_dir>
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "docs", "enterprise-audit", "charters"))
SHOTS, SCRATCH = sys.argv[1], sys.argv[2]

C = {}

C["01-business-strategy"] = ("Business Strategy & Model", """
Your question: what does this business sell, to whom, through which journey, and where is
money or growth being left on the table?

Examine
- Every offer on the site: `package/*`, `umrah-packages/*`, `hajj-packages`, `visas/*`,
  `apply-visa/*`, `tours`, `flights`, `hotels`, `transport`, `group-tickets`, `services/*`,
  `ramadan-offer`, `ramadan-umrah-packages-2027`, `umrah-cost-from-pakistan`,
  `info/*` (payment, refund, terms). Use `evidence/main_text.json`.
- For each service line: is there a price, a way to buy or book, or only "ask on WhatsApp"?
  What happens after the visitor acts (read `assets/js/mf-booking.js`, `mf-visa.js`,
  `mf-enquiry.js`, `mf-plan.js`, `mf-track.js`, `mf-attribution.js`)?
- The owner's own plans in this repository: `docs/OWNER-TODO.md`, `docs/SEO-PLAN.md`,
  `docs/PROPOSALS/`, `docs/ARCHITECTURE.md`, `README.md`. Treat them as context, not fact
  about the market.
- The calendar. Today is 2 December 2026. Work out, from public sources, when Ramadan 2027
  and Hajj 2027 fall and what that means for what should be on sale now. State your source.

Deliver
- The business model in plain words: customer segments, service lines, how each makes
  money as far as the site shows, the journey from first visit to paid booking, and which
  steps are manual.
- A table of service lines: page(s), price shown or not, booking path, lead capture, what
  is missing.
- The five to eight growth levers you would pull first, each tied to evidence on the site.
- Business risks visible on the site (price statements that can go stale, claims, policy
  gaps, single points of failure).
- The numbers the owner should watch weekly, and which of them the site can already
  produce.
- Questions only the owner can answer.
""")

C["02-brand-identity"] = ("Branding & Corporate Identity", """
Your question: does MavensFLY present one clear, trustworthy identity everywhere?

Examine
- The name. Count every spelling used across all pages, titles, structured data,
  `manifest.json`, the logo alt text and the console repo (`grep -rhoi 'mavens *fly[a-z &]*'`).
  Which is the legal name, which is the trading name, are they used consistently?
- Logo files (`assets/logo.png`, `assets/logo-white.png`, `favicon.*`, `icons/*`,
  `og-image.png`): size, quality, where used. Open them with the Read tool.
- Colours and fonts actually rendered: `evidence/SWEEP.md` "Design language" section and
  `assets/css/site.css` custom properties, against the stated brand (navy #102748, blue
  #004577, ice blue #0E7BDA; Montserrat + Nunito).
- Tagline, tone of voice, how the company describes itself on `/about`, `/contact`, the
  home page, the footer and in structured data.
- Trust marks and claims: "Government Registered" and any licence, membership, award or
  year stated. For each: where it appears, how often, and whether the site gives anything
  a customer could check (a number, a certificate, a link). Do not judge whether the claim
  is true; say what a sceptical customer can and cannot verify.
- Contact identity: phone, WhatsApp, email address and its domain, social profile links.
- How the brand appears in public search results (web search for the brand name). Report
  only what you actually see, with the date.

Deliver
- A consistency table: element, variants found, count, recommended single form.
- What makes the brand feel premium today and what cheapens it, with screenshot file names.
- A one-page brand rule sheet the owner could approve: name usage, logo usage, colour
  roles, type, voice, the trust line.
- Any change to a claim or to visible branding is `owner-content` or `owner-visual`.
""")

C["03-ui-ux"] = ("UI/UX", """
Your question: can a first-time visitor on a phone find the right offer, understand it,
and act, without confusion?

Examine
- Navigation and structure: what the header, the mobile menu, the bottom bar and the
  footer link to, against everything the site has (`evidence/INVENTORY.md`). What can a
  visitor not reach from the menus?
- Each template, on phone and desktop, using the screenshot slices: home, Umrah hub,
  duration page, city page, package detail, booking form, visa hub, visa detail, visa
  application, tours, destination, guide, city agency page, contact, FAQ, track, plan,
  account, travel assistant, policies, 404.
- Real interaction on the local copy at http://127.0.0.1:8188 with Playwright, at 390 px
  and 1440 px: open the menu, open the enquiry sheet, fill and submit forms with good and
  bad input, use the keyboard only, use the browser back button, follow each main journey
  from home to "sent". Screenshot what you find into your scratch folder.
- Accessibility: `evidence/SWEEP.md` axe results, plus focus visibility, labels, error
  messages, colour contrast of real text, heading order.
- States: loading, empty, error, success. What does the visitor see when something fails?

Deliver
- A heuristic review with severity per finding and the screenshot that shows it.
- Journey maps for the three most valuable journeys (Umrah package, visa, general enquiry):
  each step, the friction, the fix.
- A proposed navigation model that covers the whole site.
- Anything a visitor would see changed is `owner-visual`. Broken behaviour (a control that
  does nothing, a form that cannot be submitted, a trap) is a verified functional bug.
""")

C["04-visual-design"] = ("Creative Director & Visual Design", """
Your question: does the site look like a premium international travel brand, and exactly
what would make it so without losing what already works?

Examine
- Every key template in the screenshot slices, phone, tablet and desktop.
- The rendered design language in `evidence/SWEEP.md` and `sweep.json`: font sizes in use,
  weights, colours, background colours, corner radii, shadows. Count how many distinct
  values there are; a premium system uses few.
- `assets/css/site.css`: custom properties, spacing values, breakpoints, component styles.
- Imagery: the 12 photographs in `assets/`. Open each. Quality, relevance, repetition
  across 168 pages (`sweep.json` → `imgs`), cropping, text over images.
- Hierarchy on each template: what the eye lands on first, second, third; whether that is
  what the business wants.
- For reference only, how leading travel brands present packages and trust (describe
  principles; do not copy any design).

Deliver
- An honest verdict per template: what already reads as premium (keep), what reads as
  template-like or dated (change), with screenshot file names.
- A proposed visual direction precise enough to build from: type scale (sizes, weights,
  line heights for h1–h3, body, small), colour roles using the brand colours, spacing
  scale, radius and shadow rules, button and card styles, image treatment, icon style,
  motion rules. Give actual values.
- For the home page, the Umrah hub and the package detail page: a section-by-section
  description of the proposed layout at phone and desktop width.
- Every item here is `owner-visual`: nothing visual ships without approved screenshots.
""")

C["05-architecture"] = ("Technical Architecture & System", """
Your question: is the platform built so that it stays correct, safe to change and cheap
to run as the business grows?

Examine
- The public site as a system: 174 hand-written HTML files with no build step. Measure the
  duplication: is the header, footer, `<head>` boilerplate and structured data identical
  across pages or has it drifted (hash the header/footer block of every page and count
  variants)? In how many files does one price live (`grep -rl '285,000'`)? What does it
  take to change a price, a phone number or a menu item?
- `assets/js/`: what each module does, which pages load which, dead or duplicated code,
  the config layering (`mf-config.js`, `mf-production-config.js`, `mf-staging-config.js`),
  the Firebase write paths and the production guard.
- Data flow end to end: public form → Firestore collection → staff console. Read
  `firestore.rules` (this repo) for the collections the public site writes
  (`bookings`, `inquiries`, documents) and `server/` for what reacts to them.
- Deploy and environments: `Dockerfile`, `nginx.conf`, `.dockerignore`, commit history
  (`git -C /home/user/mavensflyhtml log --stat | head -200`), `docs/COOLIFY-DEPLOY.md`,
  `docs/ROLLBACK-RUNBOOK.md`. Staging: is there one that works?
- Leftovers: the old Flutter storefront and `tool/seo` prerender in this repo, the old
  hosts still serving it (`evidence/LIVE.md`), the unused `_redirects` and meta-refresh
  stubs, the empty `README.md` of the site repo.
- Quality gates: this repo runs many build checks (`tool/build/`). What checks does the
  public site have before a change goes live? (Look for any CI config.)

Deliver
- An architecture map in words: components, hosts, data stores, who calls whom.
- Verified structural defects with evidence.
- A recommended target architecture and a migration path in small safe steps, with what
  each step buys. Keep what works: static HTML is fast and crawlable; do not propose a
  rewrite for its own sake.
""")

C["06-performance"] = ("Pre-rendering, SSR & Frontend Performance", """
Your question: how fast is the site for a visitor on a mid-range Android phone in
Pakistan, what makes it slow, and what fixes buy the most?

Examine
- `evidence/LIGHTHOUSE.md` and `lighthouse.json` (and the raw JSON in `lighthouse-raw/`
  for request-level detail: `audits["network-requests"]`, `render-blocking-resources`,
  `largest-contentful-paint-element`, `lcp-lazy-loaded`, `uses-responsive-images`,
  `modern-image-formats`, `unused-css-rules`, `unused-javascript`, `font-display`,
  `third-party-summary`, `mainthread-work-breakdown`, `bootup-time`).
- Rendering method: confirm from the source that each template is complete HTML before
  JavaScript runs. Find content that only appears after JS (`sweep.json` →
  `renderedMainWords` against `inventory.json` → `words_main`; `main.js`, `group-*.js`
  `innerHTML`).
- The critical path of the home page and a package page: what blocks first paint (Google
  Fonts stylesheet, `site.css`, scripts in `<head>`), in what order, what the largest
  element is and why it is late.
- Images: format, pixel size against displayed size, missing `width`/`height`, lazy
  loading, the hero image (`evidence/SWEEP.md` image sections, `inventory.json` assets).
- Delivery: `evidence/LIVE.md` — compression per type, cache headers at the origin and at
  Cloudflare, `cf-cache-status`, HTML never cached at the edge, assets not fingerprinted,
  HTTP version, time to first byte.
- JavaScript: bytes and execution per page, what is loaded on pages that do not need it.
- Fonts: families, weights requested, `font-display`, preconnect, self-hosting option.

Deliver
- Measured lab results against the targets (LCP 2.5 s, INP 200 ms, CLS 0.1) per template,
  with the test conditions stated every time. INP cannot be measured in the lab; say so and
  give the Total Blocking Time and the risk instead. Never present lab numbers as field
  data, never invent a score.
- The causes of slow LCP, ranked, each with evidence.
- A fix list ordered by gain for effort. For each: what changes, where, the expected
  effect (qualitative unless you measured it), and whether it changes anything visible.
""")

C["07-technical-seo"] = ("Technical SEO", """
Your question: can search engines crawl, understand and index every page correctly, with
one clear URL per page?

Examine (all measured in `evidence/INVENTORY.md`, `inventory.json`, `LIVE.md`, `live.json`)
- Sitemap against reality: real pages missing from `sitemap.xml`, `lastmod` accuracy
  against git history, anything in the sitemap that should not be.
- Internal linking: pages with no inbound link at all, pages reachable only through
  JavaScript or only through WhatsApp links, link depth from the home page (compute it
  from `inventory.json` anchors), the visa hub linking to WhatsApp instead of its own
  country pages.
- Canonicals, `robots` meta, `X-Robots-Tag`, the 404 page status, soft 404s.
- Redirects: chains, the protocol of the `Location` header on the six legacy routes,
  www, http, trailing slash, `/index.html`, upper-case and query-string variants.
- Duplicate hosts: the old storefront on `admin.mavensflytravel.com`, `mavensfly.web.app`
  and `mavensfly.firebaseapp.com` — status, canonical, robots, sitemap on each.
- robots.txt as served. Structured data: types per template, validity, required and
  recommended properties, consistency with visible content.
- `<head>` hygiene: the double-escaped `&amp;amp;` in social tags, `hreflang`, `lang`,
  viewport, meta keywords, title and description lengths.
- Near-duplicate page bodies and what they mean for indexing.

Deliver
- Verified technical SEO defects, each with the count of pages and example URLs.
- A crawl-map summary: how many pages at each click depth, how many unreachable.
- The exact corrected `sitemap.xml` rules, redirect rules and header rules you recommend,
  described precisely enough to implement.
- Do not claim anything about Google's index: you have no Search Console access.
""")

C["08-onpage-keywords"] = ("On-page SEO & Keyword Strategy", """
Your question: is every page aimed at one clear search need, and does the site have a
page for every search need worth winning?

Examine
- Every indexable page's title, description, H1, H2s, first paragraph and word count
  (`inventory.json`, `main_text.json`).
- Overlap: `inventory.json` → `summary.near_duplicates_ge_0_5`, the twelve
  `/travel-agency-in-<city>` pages, the twelve `/umrah-packages/<city>` pages, the six
  duration pages, `/umrah-packages` against `/services/umrah-packages`,
  `/visas/<country>` against `/apply-visa/<country>`. Which pages compete for the same
  query?
- Year and season: titles and copy that say 2026 in December 2026; Ramadan 2027 and Hajj
  2027 pages.
- Real search results: for 12 to 15 priority queries a Pakistani customer would type (for
  example Umrah packages from Lahore, Umrah package price Pakistan 2027, Ramadan Umrah
  package 2027, Dubai visa from Pakistan, travel agency in Lahore), run a web search and
  record the date, who appears, what kind of page wins, and whether mavensflytravel.com
  appears in what you saw. This is an observation, not a rank tracker; say so.

Deliver
- A keyword-to-page map covering every indexable page: URL, primary search need, intent
  (know / compare / buy / local), current title, verdict, recommended title, H1 and
  description. Put the full table in your `.md` report.
- For each priority keyword: intent, target page, current position if you could observe
  it (otherwise "not measured"), search volume and difficulty only if a source you can
  name states them (otherwise "not reliably available"), the recommended optimisation and
  the business value.
- Cannibalisation groups and what to do with each (merge, differentiate, redirect,
  canonical).
- Missing pages worth creating, in priority order, with the search need each serves.
- No keyword stuffing, no doorway pages, no mass-produced pages.
""")

C["09-aeo"] = ("Answer Engine Optimization", """
Your question: when someone asks a question that MavensFLY can answer, is the answer on
the site in a form an answer box, a voice assistant or an AI summary can lift cleanly?

Examine
- Every question-and-answer block on the site: `/faqs`, FAQ sections on other pages, the
  `FAQPage` structured data (`inventory.json` → `pages[...].jsonld`). Does the markup
  match the visible text word for word? Are answers direct, complete and dated?
- Guides (`guides/*`), cost pages, visa pages: is the direct answer in the first 40 to 60
  words under a question-shaped heading? Are steps numbered, are comparisons in tables,
  are fees and timings stated with a date?
- The questions people actually ask: use web search to collect real question phrasings
  for the main topics (Umrah cost, Umrah visa for Pakistanis, documents, timings, Ramadan
  Umrah, visa requirements per country). Map each to the page that answers it, or to a gap.
- Facts that must not be stated without the owner confirming them: prices, visa fees,
  processing times, policies. Flag them `needs-owner-data`; never write a new figure.

Deliver
- A question map: question, page that answers it today, quality of the answer, fix.
- The answer-block pattern you recommend, with two worked examples rewritten from existing
  page text only.
- An accurate statement of what FAQ, HowTo and other markup can and cannot earn in Google
  today (check current public documentation; do not promise rich results).
""")

C["10-geo"] = ("Generative Engine Optimization", """
Your question: when an AI system writes an answer about Umrah from Pakistan or about
travel agencies in Lahore, would it know MavensFLY exists, describe it correctly, and
have a reason to cite it?

Examine
- Entity clarity: is there one consistent statement of who the company is (name, what it
  does, where, since when, registration, people) on `/about`, the home page, the footer
  and the `TravelAgency` structured data? Do they agree?
- Evidence of first-hand expertise on the guides and cost pages: author, date published
  and updated, sources linked (official Saudi and Pakistani sources), original detail,
  original photographs. Count how many guides have each.
- Citable material: dated price tables, checklists, comparisons, definitions, statistics
  with a source. Count them. Unsupported superlatives count against.
- The brand's footprint outside its own site: web search for the brand name and phone
  number; list the kinds of places it appears (social profiles, directories, maps, review
  sites, news). Report only what you see, with the date. Do not create anything.
- Consistency between structured data and visible content.

Deliver
- What a generative engine can and cannot learn about MavensFLY today.
- The specific on-site changes that raise the chance of being cited: entity page, author
  and date lines, sources, data tables, a facts page. Describe each concretely.
- Legitimate off-site steps the owner can take himself.
- Never recommend fake reviews, paid mentions passed off as editorial, invented
  statistics or misleading markup.
""")

C["11-ai-readiness"] = ("AIO & AI Search Readiness", """
Your question: can AI crawlers and AI search products reach, read and correctly reuse the
site's content, and is anything worth adding for them?

Examine
- Access: `evidence/live-robots.txt` rule by rule for each AI crawler (retrieval crawlers
  against training crawlers), and `live.json` → `bots` for what those user agents actually
  receive. Note what you cannot see (Cloudflare bot settings).
- Readability without JavaScript: which content exists only after scripts run
  (`sweep.json` `renderedMainWords` against `inventory.json` `words_main`; the visa hub
  cards; anything built with `innerHTML` in `assets/js/main.js` and `group-*.js`).
- Machine-readable facts: structured data per template (`inventory.json`
  `jsonld_types`). Are package prices, durations, inclusions, visa fees and processing
  times available as data, or only as prose? Are breadcrumbs, articles, the organisation
  and the local business described?
- `llms.txt`: it returns 404 today. Assess it honestly. Check current public statements
  from the major AI search providers on whether they read it. Do not assume a benefit.
- Bing: several AI search products draw on Bing's index. Is there any sign of Bing
  Webmaster verification or IndexNow?
- Duplicates an AI crawler could pick up instead of the real site (`evidence/LIVE.md`,
  other hosts).
- Freshness signals: dates on pages, `lastmod`, year in titles.

Deliver
- A readiness scorecard per template with evidence.
- A short, honest list of what is worth doing, ordered by confidence that it helps, and a
  list of fashionable things that are not worth doing, with the reason.
""")

C["12-google-indexing"] = ("Google Search & Indexing", """
Your question: what stands between this site and being fully and correctly indexed by
Google, and what should the owner do in Search Console this week?

You have no Search Console access. **You may not state that any page is or is not
indexed.** A `site:` web search is weak, incomplete evidence; if you use it, label it as
that, give the date and the exact query.

Examine
- Indexability signals for every page family from `inventory.json` and `live.json`:
  status, canonical, robots, sitemap membership, inbound links, duplication.
- Things that confuse Google about which URL or host is the real one: the three other
  hosts in `evidence/LIVE.md`, URL variants that all return 200, redirects that pass
  through `http://`.
- Verification: is there a Google or Bing verification tag in the HTML? (There may be DNS
  verification you cannot see.)
- Which rich results the site could legitimately qualify for today, by template, from
  current Google documentation, and what is missing for each.
- Quality signals Google's own guidance stresses for this kind of site (money and travel
  decisions): who is behind the site, policies, contact details, accuracy, original
  content, thin or near-duplicate pages, pages made for search engines.
- If you run web searches for the brand and for `site:mavensflytravel.com`, record
  exactly what appeared.

Deliver
- An indexing risk register by page family.
- A step-by-step Search Console checklist the owner can follow on a phone: what to open,
  what to check, what a good and a bad result looks like, what to send back to us.
- A seven-day indexing sprint: what to fix first, what to submit, what to watch.
- An honest statement of what can and cannot move within seven days. Never promise a
  ranking.
""")

C["13-local-seo"] = ("Local SEO & Google Business", """
Your question: when someone in Lahore, or in another Pakistani city, searches for a travel
agent or an Umrah agent near them, does MavensFLY deserve to appear, and does it?

Examine
- Name, address and phone everywhere on the site and in structured data: extract every
  variant of the address and phone (`grep`), count them, find inconsistencies.
- The `TravelAgency` structured data: address, coordinates, opening hours, map link,
  images, price range, `sameAs`, `areaServed`.
- The contact page and footer: map, directions, opening hours, parking, landmarks, photos
  of the real office.
- The twelve `/travel-agency-in-<city>` pages and twelve `/umrah-packages/<city>` pages.
  Read several in full. Do they say honestly how a customer in that city is served (the
  office is in Lahore)? How much of each page is unique (`near_duplicates_ge_0_5`)? Would
  Google's guidance class them as doorway pages?
- The Google Business Profile: you cannot open the owner's account. Use web search to see
  whether a public listing appears for the business name and what it shows. Report only
  what you see, with the date; if nothing appears say "not found in search", not "does
  not exist".
- Reviews: what the site shows on `/reviews` and elsewhere, and where real reviews live.

Deliver
- A name/address/phone consistency table and the single correct form to use everywhere
  (ask the owner to confirm it).
- The corrected local business structured data, described field by field.
- A verdict on the city pages with a concrete plan: keep and make genuinely useful, merge,
  or retire.
- A Google Business Profile checklist for the owner, and an honest review-collection
  process. Never fake reviews, never fake addresses.
""")

C["14-content"] = ("Content Strategy & Copywriting", """
Your question: is the writing accurate, useful, persuasive and distinctly MavensFLY's own,
and what should be written next?

Examine
- All page text in `evidence/main_text.json`, by family: home, packages, duration and city
  pages, Hajj, visas, tours, destinations, guides, services, city agency pages, about,
  contact, FAQ, reviews, news, policies.
- Quality per family: does the first screen say what is offered, for whom, at what price,
  and what to do next? Reading level, sentence length, specificity, repetition,
  boilerplate shared across pages, empty phrases.
- Accuracy risk: every price, fee, processing time, date, policy and promise. List where
  each figure appears and whether the same figure differs between pages. You cannot
  confirm a figure is right; flag for the owner.
- Freshness: years, seasons, "new", "2026".
- Thin and placeholder pages (`/reviews`, `/news`, `/account`, service pages under 200
  words).
- Calls to action: wording, variety, relevance to the page.
- Policies (`info/*`): are refund and cancellation terms clear to a customer?

Deliver
- A content scorecard by family.
- Rewrites for five high-value spots (home hero, Umrah hub introduction, one package page
  summary, the visa hub introduction, the about page opening), using only facts already
  on the site. Mark anything that needs a fact from the owner.
- A content plan for the next eight weeks tied to the real season (state your source for
  the dates of Ramadan and Hajj 2027): what to write, for which search need, on which URL.
- A house style sheet: voice, words to use and avoid, how to write prices, dates and
  claims.
- All of this is `owner-content`.
""")

C["15-cro"] = ("Conversion Rate Optimization", """
Your question: of the people who arrive, why would some not enquire or book, and what
changes would turn more of them into leads?

Examine
- The first screen of every key template on a phone: `evidence/SWEEP.md` "First screen"
  section and the `-fold.jpg` screenshots. Is there one obvious next step? How many
  competing actions?
- Every conversion path on the local copy (http://127.0.0.1:8188) with Playwright: the
  home enquiry form, the enquiry sheet, the package → book flow, the visa application,
  the plan wizard, WhatsApp buttons, phone links. Count fields, steps and required
  inputs; trigger every validation message; record what the visitor sees on success and
  on failure. Read `assets/js/mf-enquiry.js`, `mf-booking.js`, `mf-visa.js`, `mf-plan.js`
  to learn what happens on the live site: which actions create a lead for staff and which
  only open WhatsApp (see `MF.config.enquiryWriteEnabled`).
- Trust at the moment of decision: price clarity, what is included, policies, bank
  details, who the company is, real proof. What is present, what is missing.
- Friction: page length (`screens` in `sweep.json`), speed (`evidence/LIGHTHOUSE.md`),
  dead ends, pages with no call to action, links that leave the site.
- Measurement: which conversions are tracked as events (`assets/js/mf-analytics.js` and
  every `MF.analytics.event` / `dataLayer.push` call). Which important actions are not.
- You have no analytics access: no conversion rate can be stated. Do not invent one.

Deliver
- A funnel description per journey with the leak at each step and its evidence.
- A ranked test backlog: change, hypothesis, expected direction, effort, how to measure.
- Quick wins that need no visual redesign, separated from those that do
  (`owner-visual`).
""")

C["16-mobile"] = ("Mobile & Responsive", """
Your question: is the site excellent on the phones Pakistani customers actually use,
at every width from 320 px to tablet?

Examine
- `evidence/SWEEP.md` and `sweep.json` at phone width for every page: horizontal overflow,
  tap targets under 44 px and under 24 px, text under 12 px, how much of the screen fixed
  bars cover, page length, layout shift.
- The phone and tablet screenshot slices for every key template.
- Narrower and wider phones yourself, on the local copy with Playwright: 320, 360, 412 and
  430 px wide, and landscape. Screenshot any break into your scratch folder.
- `assets/css/site.css`: breakpoints, fluid type, safe-area insets, `100vh` use,
  hover-only interactions.
- Forms on a phone: input types, `inputmode`, `autocomplete`, the on-screen keyboard
  covering fields or buttons, sheets and their scroll behaviour.
- The bottom bar, the sticky header and the WhatsApp button: overlap with content and
  with each other, behaviour with the keyboard open.
- The "Install the app" promise: `manifest.json`, icons, what the install sheet does, and
  whether there is a service worker. Say exactly what a visitor gets.
- Tablet (768 px): is it a designed layout or a stretched phone layout?

Deliver
- Verified mobile defects with the page, the width and the screenshot.
- A table of tap-target and small-text offenders by component (one row per component, not
  per page).
- Recommendations split into fixes with no visible change, and visible changes
  (`owner-visual`).
""")

C["17-security"] = ("Security & Reliability", """
Your question: what could go wrong for the business or its customers, how likely is it,
and what is the cheapest fix? Passive review only: read code and configuration, read
response headers. No intrusive testing of any kind.

Examine
- Response headers on the public site and the console host (`evidence/LIVE.md`,
  `live.json`): HSTS, content type options, framing, referrer policy, content security
  policy, permissions policy.
- Files served that should not be (`live.json` → `notfound`): `nginx.conf`, config files.
  Say precisely what each exposes; public Firebase web config is not a secret, a staging
  host name may still be worth hiding.
- The public write surface: `firestore.rules` in this repo for every collection the
  public site can create (`bookings`, `inquiries`, booking documents and others). What
  validation, size limits and abuse protection exist? What could a hostile visitor fill
  the database with? Is App Check or any rate limit in place? Read the rules; do not test
  them against the live database.
- Customer data handling in the public flows: what personal data and documents are
  collected (`mf-booking.js`, `mf-visa.js`), how they travel and where they are stored,
  what the privacy policy says against what the code does.
- Third-party code: scripts loaded from other origins, dynamic imports, integrity
  attributes.
- The old hosts still serving the old storefront and what they expose.
- Reliability: single container, health check, rollback (`docs/ROLLBACK-RUNBOOK.md`),
  staging, monitoring and alerting, backups (look for evidence in `docs/` and `server/`),
  what happens to forms when Firebase is unreachable.
- The console repo's `SECURITY.md` and `docs/COMPLIANCE.md` for stated practice.

Deliver
- A risk register: risk, evidence, likelihood, impact, fix, effort.
- The exact security headers you recommend for `nginx.conf`, including a content security
  policy that fits the scripts and fonts the site really loads (list them from the source).
- Never print a key, a token, a customer detail or a full internal host name in your
  report; cite file and line instead.
""")

C["18-analytics"] = ("Analytics, Tracking & MarTech", """
Your question: can the owner see where leads come from and what they are worth, and is
anything double-counted, missing or broken?

Examine
- Tags on the page: Google Tag Manager container id and where it loads (every page? the
  404 page? the old hosts in `evidence/LIVE.md`?). Any other pixel or tag in the HTML or
  JS (`grep -rhoiE 'gtag|fbq|ttq|clarity|hotjar|G-[A-Z0-9]{6,}|AW-[0-9]+' `).
- What the container itself contains: fetch the public container script once
  (`curl -s 'https://www.googletagmanager.com/gtm.js?id=<the id>'`) and list the tag
  types, measurement ids and triggers you can identify in it. Reading it is passive; do
  not load it in a browser against the live site and do not change anything.
- Events the site sends: every `MF.analytics.event`, `gtag(` and `dataLayer.push` call in
  `assets/js/`, when it fires, and whether the container has a matching trigger. Which
  conversions fire only after a database write succeeds?
- Attribution: `assets/js/mf-attribution.js` — what is captured, what is stored on a lead,
  what is not stored on a booking.
- Click tracking on WhatsApp and phone links: is each click an event?
- Search engine verification tags, consent handling, cross-host pollution (the same
  container firing on other hosts).
- You have no access to Google Analytics, Ads, Search Console, Business Profile, Bing or
  Clarity. For each, say "access not available" and list exactly what the owner should
  check and send back. Do not guess whether an integration works.

Deliver
- A tracking map: action, event name, where it fires, whether it reaches a tag, verdict.
- An integration status table (connected in code / visible in the container / cannot
  verify without access).
- A measurement plan: the events, conversions and reports the owner needs, in priority
  order.
- Hard rules: never recommend installing a tag that already exists, never invent an id,
  never touch advertising campaigns or budgets.
""")

C["19-competitors"] = ("Competitor & Market Intelligence", """
Your question: who does MavensFLY compete with for a Pakistani customer's Umrah, visa or
tour enquiry online, what do they do better, and where can MavensFLY be clearly different?

Do
- Find the real competitors by searching the way customers search (Umrah packages from
  Pakistan, Umrah packages Lahore, Ramadan Umrah 2027, visa services Lahore, Dubai visa
  from Pakistan, travel agency Lahore). Pick six to ten sites that actually appear,
  including at least two large national players and at least two Lahore-sized agencies.
  Record the date and query for each.
- For each, read the public home page, an Umrah listing and a package page (fetch the
  pages; do not sign up, submit forms or contact them). Note: positioning line, how
  packages are structured and priced, price transparency, what trust proof they display
  (report it as "displayed on their site", you cannot verify it), booking or payment
  options, tools (search, filters, calculators, instalments, chat), content depth,
  structured data types, apparent site quality on a phone.
- Compare with MavensFLY using `evidence/INVENTORY.md`, `main_text.json` and the
  screenshots.

Deliver
- A comparison table: competitor, positioning, offer structure, price transparency,
  trust proof displayed, conversion tools, content, notable strengths, notable weaknesses.
- What customers in this market evidently expect that MavensFLY lacks.
- Where MavensFLY is already ahead (be specific).
- Three to five positioning options the owner could choose between, with the evidence
  for each.
- Describe and compare only. Never copy a competitor's wording, images or layout. Never
  invent a competitor fact; if a page would not load, say so.
""")

C["QC-functional-flows"] = ("Chief Auditor QC: functional flow testing", """
Your question: does every interactive thing on the site work, at phone and desktop width,
and what does a visitor see when it does not?

Work only on the local copy at http://127.0.0.1:8188 with Playwright (block
`googletagmanager.com` and `google-analytics.com`). On the local host the database wiring
is dormant, so you are exercising the same code a visitor runs, on the "could not save"
path. Read the JavaScript to establish what happens on the live "saved" path, since you
must not exercise it.

Test, at 390 px and 1440 px, with screenshots into your scratch folder
- Header menu, mobile menu (open, close, escape key, link works, focus), bottom bar, every
  footer link, the skip link if any.
- Home enquiry form `#enquiryForm` and the enquiry sheet from each button that opens it:
  empty submit, bad input, good input, what the visitor sees afterwards, where the data
  goes (read `mf-enquiry.js`, `main.js`).
- Package page → Book: `/package/umrah-economy-15` → `/book/umrah-economy-15`. Every
  field, every validation message, file upload with a wrong type and an oversized file
  (make test files in your scratch folder), submit, the result screen, the reference
  number shown, what the visitor is told to do next.
- Visa application `/apply-visa/uae` (and one more country): same.
- `/plan` wizard, `/track` (with a wrong reference; the track API is blocked on the local
  copy, so also read `mf-track.js`), `/account`, `/travel-assistant`, shortlist or compare
  if present, the install sheet, FAQ accordions, any tabs, filters or carousels.
- Deep links and edge cases: `/book/<unknown id>`, a page opened with a `?utm_source=`
  query, the 404 page's links, the browser back button after opening a sheet, double
  submit, JavaScript disabled (does the page still show its content and a way to
  contact?).
- Console errors on every page are already in `evidence/SWEEP.md`; explain any you find.

Deliver
- A test matrix: flow, viewport, steps, expected, actual, pass or fail, screenshot.
- Each failure as a verified issue with exact reproduction steps.
- A list of what could not be exercised locally and how to test it safely on staging.
Your agent id is `QC` and your issue ids look like `AQC-01`.
""")

os.makedirs(OUT, exist_ok=True)
for slug, (name, body) in C.items():
    nn = slug.split("-")[0]
    text = (f"# Charter — Agent {nn}: {name}\n\n"
            f"Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.\n"
            f"{body}\n"
            f"## Your paths\n\n"
            f"- Report: `docs/enterprise-audit/agents/{slug}.md`\n"
            f"- Data: `docs/enterprise-audit/agents/{slug}.json` (agent id `{nn}`, issue ids `A{nn}-01`, `A{nn}-02`, …)\n"
            f"- Screenshots to read: `{SHOTS}`\n"
            f"- Your scratch folder (scripts, your own screenshots, notes): `{SCRATCH}/{nn}`\n"
            f"- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/{slug}.json`\n")
    open(os.path.join(OUT, slug + ".md"), "w", encoding="utf-8").write(text)
    os.makedirs(os.path.join(SCRATCH, nn), exist_ok=True)
print(len(C), "charters written to", OUT)
