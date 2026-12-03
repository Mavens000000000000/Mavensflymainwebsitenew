# Agent 12 — Google Search & Indexing

Audit date: 3 December 2026. Data file: `12-google-indexing.json` (9 issues, ids A12-01 to A12-09).

## The short version

1. **Nothing blocks Google.** Every real page opens, names its own address correctly and can be read without scripts. This is the hard part and it is done. Keep it.
2. **Nobody knows what Google holds today.** The website was replaced between 21 and 28 November. The last recorded look at Google Search Console was 16 November. I have no access to it, so **I do not say any page is or is not in Google.** A 30-minute check on your phone (checklist below) answers it.
3. **Google is being shown too much weak material.** 47 of the 167 open pages are forms, empty pages, repeats or city copies. A tested fix for 23 of them is ready and waiting for your approval.
4. **The pages that prove who you are have no links to them.** About, refund, terms, privacy and payment pages exist, but no menu or footer points to them.
5. **Seven days can fix the signals. It cannot move rankings.** No ranking is promised anywhere in this report.

## What I looked at

- All 174 HTML files, grouped into page families: does each open, what address does it claim, is it in the sitemap, do other pages link to it, how much of its text is repeated.
- The three other web addresses that still show the site.
- Ownership proof for Google and Bing: tags in the pages, files on the server, and the domain's public DNS records.
- Your own notes in the project about Search Console, Bing and the Google profile.
- The fixes already prepared on a branch (read only).
- Google's current documentation, read on 3 December 2026: structured data gallery, product snippet, review snippet, breadcrumb, local business, spam policies, helpful content, duplicate addresses, recrawl requests, Search Console property types, Removals tool.
- Five web searches for the brand, recorded below.
- The 270 findings my colleagues have already registered, so that I do not repeat them. Where one of theirs matters here I give its id (for example A07-03).

## What is working — keep it

| What | Proof |
|---|---|
| All 167 real pages answer "200 OK", declare their own address as the official one, and none is hidden from Google by mistake | inventory.json, live.json |
| A wrong address gives a true "not found" (404) | LIVE.md |
| The text is in the page itself; Google does not need to run scripts | SWEEP.md: only `/visas` gains text from a script |
| `robots.txt` is served exactly as written, welcomes Googlebot and Bingbot, names the sitemap | LIVE.md; robots.txt line 78 |
| `http://` and `www.` reach the real address in one permanent redirect | LIVE.md |
| Internal links are clean: 0 of 4,949 use a tagged, trailing-slash or redirecting address | my count over inventory.json |
| Every page has its own title and description; no duplicates | INVENTORY.md |
| Prices in the hidden product data match the visible price on all 10 package pages | my comparison |
| No invented star ratings anywhere | inventory.json: 0 pages |
| Google ownership is proved through DNS, the strongest method | DNS lookup 3 Dec 2026; docs/SEO-PLAN.md line 18 |
| The 12 Umrah city pages have real local detail (airport, airlines, city price). Keep them | main_text.json |
| A tested set of fixes is ready | docs/enterprise-audit/fixes/README.md |

## Indexing risk register, by page family

"Open" means Google is allowed to index it today. "No path" means you cannot reach the page by clicking from the home page. "Repeated" is the share of a page's text that also appears on a sister page of the same family (my measure, median).

| Family | Pages | In sitemap | No path from home | Repeated | Risk | What to do |
|---|---|---|---|---|---|---|
| Home | 1 | 1 | 0 | n/a | Low | Keep. Request re-read after fixes |
| Package pages `/package/…` | 10 | 10 | 0 | 51% | Low | Keep. Best-placed family. Only pages that can earn a price line in Google (A12-06) |
| Guides `/guides/…` | 26 | 26 | 0 | 26% | Medium | Keep. Add source, date and a named checker (A12-04). Short: 198–380 words |
| Destinations `/destinations/…` | 20 | 20 | 0 | 46% | Low–Medium | Keep. Wrong-place photos are A08-12 |
| Country visa pages `/visas/…` | 20 | 20 | 19 | 59% | **High** | Keep and link: the visa page sends people to WhatsApp instead (A07-02). Two prices and a builder's label on 14 (A19-07) |
| Umrah city pages `/umrah-packages/<city>` | 12 | 12 | 12 | 58% | Medium | Keep and link. Local promises need your confirmation (A13-12) |
| Umrah "days" pages `/umrah-packages/<n>-days…` | 8 | 8 | 0 | 85% | **High** | Consolidate. 5-day 93%, 7-day 91%, 10-day 86%, 15-day 85% repeated (A07-13, A08-06) |
| City agency pages `/travel-agency-in-…` | 12 | 12 | 12 | 65% | **High** | Keep Lahore. Merge the other 11 (A13-01, A13-02, A08-07). This is the pattern Google's spam policy names |
| Visa application forms `/apply-visa/…` | 19 | 0 | 19 | 82% | Medium | Keep out of search. Ready in batch 1 (A07-03) |
| Booking forms `/book/…` | 3 | 0 | 0 | 94%* | Medium | Keep out of search. Ready in batch 1 |
| Rate cards `/services…` | 9 | 0 | 9 | — | Medium | Redirect to the main service pages (A07-18) |
| Single pages: hubs and money pages | 16 | 16 | 8 | n/a | Medium | `/hajj-packages`, `/flights`, `/hotels`, `/transport`, `/group-tickets`, `/plan`, `/umrah-visa-assistance`, `/umrah-cost-from-pakistan` have no path from home (A07-01). Link them |
| Single pages: trust pages | 6 | 6 | 5 | n/a | **High** | `/about` and four `/info/…` policies have no links (A12-03). `/contact` is fine |
| Single pages: utility and empty | 5 | 2 | 4 | n/a | Medium | `/account` (batch 1), `/track`, `/reviews`, `/news`: keep out of search. `/travel-assistant` has no link from any page |
| Old-address redirect files | 6 | 0 | — | — | Low | Work, but pass through `http://` first (A07-04, fixed in batch 1) |
| **Other hosts** | 3 hosts | — | — | 100% | Medium | Redirect to the real site (A12-05, A07-07, A07-08) |

\* from INVENTORY.md, a different measure.

Totals: 167 open pages. 47 should be kept out, merged or redirected. 120 deserve a place. 58 of the 133 sitemap addresses have no path from the home page: for those the sitemap is the only way Google finds them.

## What is wrong (verified)

### A12-02 · High · 47 of 167 open pages are forms, empties, repeats or city copies
24 forms and utility pages, 2 empty pages (`/reviews` says "No reviews published yet" and is in the sitemap), 9 rate-card pages, 11 city agency copies, 1 page that is another page with a digit changed. Google's spam policy lists "pages targeted at specific regions or cities that funnel users to one page" as doorway abuse. I have **no evidence Google has acted against the site**; the Search Console check will show.

The prepared fix (batch 1) covers 23. Left open: `/track`, `/reviews`, `/news`, the 9 `/services` pages, the 11 city copies, the 5-day page.

**Fix:** publish batch 1 → add the same "keep out of search" rule to `/track`, `/reviews`, `/news` → your decisions on the merges → regenerate the sitemap each time. Never block these pages in `robots.txt`: Google must read a page to see the rule.

### A12-03 · Medium · About and the policy pages have no links
The footer on every page has nine links: Umrah Packages twice, Track twice, three visa links, FAQ, Contact. None goes to About or a policy. The only link to `/about` in the whole site sits in an old redirect file that visitors never see. Google's guidance says "trust is most important" and gives it more weight for topics that affect people's money.

**Fix:** a "Company" column in the footer (About, Payment methods, Refund policy, Terms, Privacy) and one Track link instead of two. First replace the placeholder wording on the policies (A01-08). Needs your approval of the look.

### A12-04 · Medium · Advice pages cite no source, no date, no person
Of 6,775 links on the site, none goes to another website except WhatsApp. 26 guides and 20 visa pages state rules and fees. All 26 guides carry the same two dates in data only Google sees (published 4 July 2026, changed 18 November 2026) and show no date to readers. The author is the company, not a person. I could not check whether the rules themselves are right.

**Fix:** one visible line per page: "Checked on <date> by <name, role> against <official source>", with the link. True dates in the page data. Start with the 10 pages you sell from most.

### A12-05 · Medium · Four hosts answer for the same pages
- **Real site:** states its address correctly.
- **Staff address** (`admin.mavensflytravel.com/umrah-packages` and others): old pages, but each points back to the real site. Probably harmless to Google already; your Search Console can confirm it, because your property covers every subdomain.
- **Two Firebase addresses** (`mavensfly.web.app`, `mavensfly.firebaseapp.com`): a two-month-old copy that answers for any address, with no pointer to the real site.

**Fix:** permanent redirects (A07-07, A07-08). Not the Removals tool: Google says a removal "lasts only about six months" and needs you to own that address in Search Console.

## What I recommend

### A12-01 · High · Run the Search Console check (needs you, 30 minutes)
See the checklist below. Everything else in search depends on it.

### A12-09 · Medium · The seven-day sprint
See below.

### A12-06 · Low · Rich results: aim only at what Google still shows
Google's gallery (read 3 December 2026) lists 25 kinds of enhanced result. FAQ and HowTo are no longer among them.

| Your page type | Hidden data on it | Can it show something extra in Google today? | What is missing |
|---|---|---|---|
| 10 package pages | Product with price | **Yes: a price line** (Google decides) | Image; a "price valid until" date you will honour. Remove the same product from 12 other pages (A07-21) |
| 137 pages | Breadcrumb | **Yes, on desktop:** a trail instead of the raw address | Nothing. Visible trail on the page has no links (A07-17) |
| All pages | Travel agency (name, address, phone) | Feeds the company panel; no result of its own | Logo link is broken (batch 1 fixes it); hours and map point (A13-06) |
| 26 guides | Article | No special display for a site like this; helps Google read title and date | Image; true dates; a named person (A12-04) |
| 83 pages | FAQ | **No.** Google stopped showing it (A07-10) | Do not add more |
| 1 guide | HowTo | **No.** Retired | Nothing |
| 20 destinations, 20 visa pages, 7 tours | TouristDestination, Service, TouristTrip | No Google display exists for these types | Leave as is |
| Any page | Review stars | **Not allowed** for your own business on your own site | See A12-07 |

### A12-07 · Low · Never mark your own review score for Google stars
There is none today. Keep it that way when reviews are added. Google's rule: a business's reviews of itself on its own site are "ineligible for star review feature". An untrue rating can lose every enhanced result. Show reviews as normal visible text; collect stars on the Google Business Profile.

### A12-08 · Low · Add the site to Bing (5 minutes)
No sign of a Bing set-up on the site. After the Google check: bing.com/webmasters → "Import from Google Search Console".

## Search Console checklist (phone, about 30 minutes)

Open **search.google.com/search-console** in your phone's browser, signed in to the business Google account. Use the menu button (three lines, top left) to move between reports. Take a screenshot at each step marked 📷.

| # | Open | Check | Good | Bad | Send us |
|---|---|---|---|---|---|
| 1 | Property list (top of the menu) | Is `mavensflytravel.com` there, marked "Domain property"? | Yes | "No properties", or only a different address | 📷 |
| 2 | Settings → Users and permissions | Who is an Owner? | Only people you know | An unknown email | 📷 |
| 3 | Indexing → Pages | The two numbers "Indexed" and "Not indexed", the chart since 28 Nov, and the table "Why pages aren't indexed" | Indexed is flat or rising, roughly 100 or more | Indexed fell after 28 Nov, or is under about 50 | 📷 chart and 📷 whole table |
| 4 | Indexing → Sitemaps | Is `sitemap.xml` listed? | Status "Success", about 133 discovered pages | Not listed (type `sitemap.xml`, tap Submit), or "Couldn't fetch" | 📷 |
| 5 | Search bar at the top: paste each of the 10 addresses in the sprint, Day 2 | "URL is on Google"? Open "Page indexing": "Last crawl" date and "Google-selected canonical" | On Google; last crawl after 28 Nov; canonical is the same address | "URL is not on Google"; a last crawl before 21 Nov; a different canonical | A note per address: on/not on, last crawl date |
| 6 | Search bar: paste `https://admin.mavensflytravel.com/umrah-packages` | What does Google say about the staff-address copy? | "Alternate page with proper canonical tag", or "URL is unknown to Google" | "URL is on Google" | 📷 |
| 7 | Settings → Crawl stats → Open report | "Host status" and the "By response" list | Green tick; mostly "OK (200)" | Red or amber; many "Not found (404)", "Server error (5xx)" or "Blocked" | 📷 |
| 8 | Settings → robots.txt → Open report | Is the file fetched, and when? | "Fetched", recent date, no errors | "Not fetched" or warnings | 📷 |
| 9 | Security & Manual actions → Manual actions, then Security issues | Any message? | "No issues detected" on both | Anything else. **Tell us the same day** | 📷 both |
| 10 | Performance → Search results → Date: last 3 months | Tabs "Queries" and "Pages" | Your name and Umrah or visa searches appear | No clicks and no impressions at all | Tap Export → Google Sheets for each tab; share both |
| 11 | Lower in the menu: "Breadcrumbs", "Product snippets", and anything else listed under Shopping or Enhancements | Counts of Valid and Invalid | Invalid = 0 | Any invalid items | 📷 each |
| 12 | Links | "Top linking sites" | Any real sites | Empty | 📷 |

In step 3, these lines in the table are **normal**: "Page with redirect", "Alternate page with proper canonical tag", and, after batch 1 is live, "Excluded by 'noindex' tag" for the forms. These need action: "Not found (404)" (tap it, tap Export, send the list: those are old addresses to redirect), "Duplicate, Google chose different canonical than user", "Soft 404", "Server error (5xx)", "Blocked due to access forbidden (403)", and large numbers under "Crawled – currently not indexed" or "Discovered – currently not indexed".

If step 1 fails, stop and tell us. The ownership record is already in your DNS, so re-adding the property should verify at once.

## Seven-day indexing sprint

| Day | Who | What |
|---|---|---|
| 1 | You | Checklist steps 1–4 and 9. Send screenshots. Approve batch 1 (already tested; no visible change) |
| 2 | Us, then you | Batch 1 goes live. You: Sitemaps → resubmit `sitemap.xml`. Then URL Inspection → "Request indexing", **once each**, for: `/`, `/umrah-packages`, `/package/umrah-economy-15`, `/package/umrah-executive-10`, `/package/umrah-vip-7`, `/ramadan-umrah-packages-2027`, `/visas`, `/tours`, `/contact`, `/travel-agency-in-lahore`. Import into Bing |
| 3 | You, then us | Export the "Not found (404)" list. We add redirects for old addresses with a clear new home (A07-05, A13-14) and redirect the Firebase and staff-address copies (A12-05) |
| 4 | Us, after you approve the look | Footer links to About and policies (A12-03). Visa page links to its 19 country pages (A07-02). Links to the stranded service pages (A07-01) |
| 5 | You decide, we do | The 24 remaining weak pages (A12-02): city copies, rate cards, 5-day page, Track, Reviews, News. New sitemap, resubmitted |
| 6 | You and us | Source, date and name on the first 10 advice pages (A12-04). Remove builder's labels (A08-11). Fix the expired Hajj deadline (A08-04) |
| 7 | You | Repeat steps 3 and 5. Write down the indexed number and last-crawl dates: this is the baseline. Set a 10-minute check every Monday |

### What can and cannot move in seven days

**Can:**
- The sitemap is re-read after you resubmit it. Search Console shows the "Last read" date.
- The ten requested pages are likely to be re-read. Google's own wording: "Crawling can take anywhere from a few days to a few weeks."
- Old addresses redirect for visitors the moment the rule is live.
- New errors stop being created.
- You get a dated baseline.

**Cannot:**
- Rankings. Not promised, not predictable in a week.
- The indexed count for the other 110 pages: weeks.
- Copies and old addresses leaving Google: weeks to months.
- A price line or any other enhanced result appearing: Google's choice.
- Asking twice does not help: "requesting a recrawl multiple times for the same URL won't get it crawled any faster", and a request "does not guarantee that inclusion in search results will happen instantly or even at all".

## Opportunities

- **Bing and Copilot** for five minutes' work (A12-08).
- **A price line under package results** once the product data is tidied (A12-06).
- **A named checker on the advice pages.** A real person and a "checked on" date with the official source is a cheap way to earn trust (A12-04).

## Web searches I ran (weak evidence)

3 December 2026, US-based web search tool. It is not Google, is not in Pakistan and does not seem to obey `site:`. It shows what one index returned, nothing more.

| Query | Results | From or about MavensFLY |
|---|---|---|
| `site:mavensflytravel.com` | 14 | 0 |
| `mavensflytravel.com` | 13 | 0 |
| `"MavensFly" Travel & Tours Lahore` | 16 | 1: a job-board profile, mustakbil.com/companies/company/138370 |
| `"Mavens FLY Travel And Tours"` | 18 | 0 |
| `site:mavensfly.web.app` | 19 | 0 |

Agent 08 saw the same on 2 December (A08-16). Agent 13 found old-site addresses in a web index (A13-14). None of this tells us what Google holds.

## What I could not check, and what you would need to provide

| Not checked | Why | What unlocks it |
|---|---|---|
| Whether any page is in Google's index | No Search Console access | The checklist above |
| Manual actions, crawl errors, search queries | Same | Same |
| Bing's view | No account | Bing import, then a screenshot |
| What Google Pakistan shows for your name | Search tool is US-based | Search "mavensfly" on a phone in Lahore, screenshot the first page |
| Whether Cloudflare slows or challenges the real Googlebot | No Cloudflare dashboard or server logs | Checklist step 7 shows it |
| Whether the visa and Umrah rules on 46 pages are right | Needs the official sources and your knowledge | Your review, page by page |
| Real-visitor speed as Google sees it | No field data | Search Console → Core Web Vitals, once there is enough traffic |

## Questions for you

1. Can you sign in to Search Console with the business Google account, and is `mavensflytravel.com` listed? If not, who set it up?
2. Does anyone else have access to it (developer, agency, former employee)?
3. Was Bing Webmaster Tools ever set up?
4. Is `mavensfly.web.app` still needed, or can it be redirected this week?
5. Who should be named on the advice pages as the person who checks them? How often can they re-check?
6. Should "Track your booking" appear in Google results, or only be reached from the site?
7. Did the previous website have pages that brought enquiries (for example the free-Umrah page)? Those addresses should be redirected, not left as "not found".
