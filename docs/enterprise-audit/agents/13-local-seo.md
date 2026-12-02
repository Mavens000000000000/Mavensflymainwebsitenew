# Agent 13 — Local SEO & Google Business

MavensFLY Travel & Tours · audited on 2 December 2026

## The answer in one minute

**The question:** when someone in Lahore, or in another Pakistani city, searches for a travel agent or an Umrah agent near them, does MavensFLY deserve to appear — and does it?

- **In Lahore, it deserves to.** There is a real office. The address and the phone number are the same on every page. I found no fake reviews and no fake addresses. That is a clean base.
- **But the proof is thin.** The site has no map, no "get directions" link, no opening hours, one office photo, and a reviews page that says "No reviews published yet".
- **Does it appear? Not measured.** I cannot open your Google account, and Google Maps cannot be read by audit tools. In my web searches on 2 December 2026 the business name brought up only old pages of your own website and one job-board profile. No map listing, no reviews, no directory. That means "not found in search", not "does not exist". A to-do file in the repository says a verified profile with 4 reviews exists. I could not see it.
- **In other cities, it does not deserve a place on the map.** There is no office there, and Google does not allow a listing without one. It can fairly appear in normal results for "Umrah packages from Karachi" with honest pages. Today eleven pages claim more than that. They say "MavensFly is a Karachi travel agency". This is the biggest risk I found.

**The five things that matter most**

1. Fix the eleven "travel agency in <city>" pages. Stop claiming a local agency, then merge them into the "Umrah packages from <city>" pages. (A13-01, A13-02)
2. Confirm and complete the Google Business Profile. It is the biggest lever for local enquiries. (A13-10)
3. Put a map link, directions, opening hours and real photos on the contact page. (A13-04, A13-05)
4. Start an honest review routine that sends customers to Google, not to WhatsApp. (A13-09)
5. Choose one business name and use it everywhere. (A13-07)

---

## What I looked at

- **Name, address and phone.** I searched all 174 page files of the public site, and its scripts, for every way the name, the address and the phone number are written, and counted them.
- **The hidden business facts written for Google** (called "structured data") on every page.
- **The contact page, the footer, the home page office block, the About page and the Lahore page** — in the source, in the evidence screenshots, and in a real browser at phone size on the local copy.
- **All 24 city pages.** I read the Karachi and Lahore agency pages and the Karachi Umrah page in full in the source, the Quetta and Lahore Umrah pages in full as text, and the unique sentences of ten more. I measured how much of each page is repeated, for all 24.
- **The reviews page**, and every trace of reviews or star ratings on the site.
- **The old web addresses** (`admin.mavensflytravel.com/contact`, `mavensfly.web.app`) for the same business details.
- **Owner documents in the repository** that deal with local search: `docs/OWNER-TODO.md`, `docs/BACKLINKS.md`, `docs/SEO-PLAN.md`.
- **The public web, on 2 December 2026:** 13 web searches, Google's published rules, a job-board profile, two pages about the office building, one public government list, and OpenStreetMap. The full log is in my scratch folder (`web-research-log.txt`).

I changed nothing on the website. I did not click or submit anything on the live site.

---

## What is working — keep it

1. **One phone number, always written the same way.** `+92 325 7359610` appears 502 times on 168 pages. All 388 tap-to-call links and all 1,098 WhatsApp links use it. There is no second number anywhere.
2. **One complete office address on every page.** Street, city, province, postcode 54770 and country are in the hidden business facts on 167 pages and in the footer on 168. The old web addresses show the same one.
3. **No fake reviews, no fake stars, no fake branch addresses.** The reviews page honestly says "No reviews published yet." There is no star-rating code anywhere. This is rare, and it is worth protecting.
4. **Every city page admits, somewhere, that the office is in Lahore.** The Umrah city pages say it well: "the office is in Lahore, the service is not".
5. **The 12 "Umrah packages from <city>" pages contain real local travel facts.** The right airport, the honest connection (Sargodha via Islamabad or Lahore, Quetta via Karachi), road times, and different prices where they really differ (Faisalabad from PKR 298,000; Multan and Peshawar from PKR 295,000).
6. **The Lahore page is a genuine local page.** Real office photo, legal name, full address, a line of directions, and the honest note "Visits are by appointment".
7. **The home page answers "Which cities do you serve?" truthfully:** all of Pakistan, online and on WhatsApp.
8. **The office photo is real and honestly labelled** in the footer credit.
9. **The plan on paper is right.** `docs/BACKLINKS.md` and `docs/SEO-PLAN.md` already say: one exact name, address and phone; no bought links; "NO doorway pages". The live site has drifted from that plan.

---

## What is wrong (verified)

Each item has an ID. The same ID is in the data file with the exact file and line.

### A13-01 · High — Eleven pages say MavensFLY is a local agency in cities with no office

- **Found:** the first sentence of every `/travel-agency-in-<city>` page reads "MavensFly is a <City> travel agency". Each page also says "our <City> desk", "your <City> team" and "our <City> agency". Six descriptions start "Best Umrah and travel agency in <City>". The Islamabad page even says "a Islamabad travel agency" — proof the sentence came from a template.
- **The honest line is hidden.** "Our registered office is in Lahore" sits inside a closed question, four phone screens down a 6.3-screen page.
- **Why it matters:** it is not true, and the customer finds out on the first call. You are asking this person to courier a passport and send a bank transfer.
- **Fix this week:** new heading "Travel agency for <City> customers — served from Lahore". New first sentence "MavensFLY is a Lahore travel agency that serves <City> customers by WhatsApp, courier and bank transfer". Replace "our <City> desk" with "our team". Remove "Best". Show the Lahore answer as normal text near the top.

### A13-02 · High — Those eleven pages are 88–94% repeated text, and nothing links to them

- **Found:** I compared every run of five words on each page with the other pages, after blanking out the city name. On the 11 non-Lahore agency pages, 76–86% of the text is the same as another city's agency page. Another 8–12% is copied from the same city's Umrah page. Only 6–12% exists nowhere else.
- **They are islands.** Each "travel agency in X" page is linked only from "Umrah packages from X", and the reverse. No menu, footer, home page or guide links to any of the 24 city pages.
- **Why it matters:** Google calls this pattern "doorway pages" — near-identical pages made for search engines. Its rules name "pages targeted at specific regions or cities that funnel users to one page". The likely result is that Google ignores them. The worse result is a spam action against the whole site.
- **Fix:** see "Verdict on the city pages" below. It needs your decision.

### A13-04 · High — No map, no directions link, no landmarks, no parking note

- **Found:** there is no map and no map link in any file of the site. The address is plain text; on a phone you cannot tap it to open Maps. The old storefront had this feature; the new site lost it. The contact page has 190 words. One photo (an indoor corridor with your banner) is reused on 10 pages. There is no photo of the building, the entrance or the signboard.
- **Why it matters:** the home page promises "A Lahore office you can walk into", and customers pay cash there. A third-floor office is hard to find from one line of text. For Google, a map link and real photos are the proof that the business is where it says.
- **Fix:** make the address a "Get directions" link. Add a small map picture that opens Maps. Add three lines: nearest landmarks, which entrance and lift, where to park. Add 4–6 real photos. I will not guess the landmarks; you supply them. You approve the design first.

### A13-09 · High — Reviews go to a private WhatsApp chat, and the reviews page is empty and hidden

- **Found:** `/reviews` says "No reviews published yet." Both "Share Your Review" buttons open WhatsApp. Nothing points to Google. No page on the site links to `/reviews`. The About page says "10K+ Happy Travelers".
- **Why it matters:** a review sent on WhatsApp helps nobody. No stranger can read it, and Google cannot count it. Reviews are the first thing people check before sending a passport, and one of the main things Google uses to rank local businesses. "10K+ happy travellers" beside "no reviews yet" reads worse than saying nothing.
- **Fix:** see "An honest review routine" below.

### A13-03 · Medium — Hidden data describes 24 separate agencies named after cities

- **Found:** behind each city page, the hidden business facts describe a second travel agency called "MavensFly Travel & Tours — Karachi", "— Multan" and so on. 22 of them have no address, which Google requires for a local business. A note in the repository shows the address was left out on purpose, because "there is no office in Multan". The type and the name still say there is an agency there.
- **Fix (nothing visible changes):** replace it with a "Service" offered **to** that city **by** the Lahore agency. Remove the extra block on the two Lahore pages.

### A13-05 · Medium — No opening hours anywhere, and three different stories about visiting

- **Found:** the home page says "A Lahore office you can walk into." The contact page says "Visit the office". The Lahore page says "Visits are by appointment". 22 pages promise "24/7 human support". The city pages say "seven days a week". No page gives days or hours.
- **Why it matters:** people cross Lahore to pay cash. If the door is closed they do not come back. Google's profile and the website must show the same hours.
- **Fix:** you decide the real pattern. Then say it once, the same way, everywhere. I have not suggested hours because I do not know them.

### A13-06 · Medium — The business card Google reads is thin, and its logo link is broken

- **Found:** the main business facts are on 167 pages. They include name, address, phone and three social profiles. They do not include the map point, opening hours, a photo or a map link. The logo link (`/logo.png`) returns "not found" (404). The real file is `/assets/logo.png`.
- **Fix:** see "The corrected business facts for Google" below. Part of it can be done now with nothing visible changing.

### A13-07 · Medium — The name is written at least seven ways

- **Found:** see the table below. Your logo, your office banner and your bank accounts say "Mavens Fly" as two words. The website text says "MavensFLY" or "MavensFly" as one word. The site says "Pvt Ltd"; the bank accounts say "SMC-Private".
- **Why it matters:** Google matches a website to a map listing by name, address and phone. Every different spelling weakens the match. And customers are asked to pay into an account whose title does not exactly match the company name on the site.
- **Fix:** you confirm the exact names. Then two forms only: one public name, one legal name.

### A13-11 · Medium — The profile text you were told to paste says "licensed" and "15+ countries"

- **Found:** `docs/OWNER-TODO.md` gives a description to paste into the Google profile. It begins "a licensed Lahore-based travel agency" and says "15+ countries". The project's own rule is: say "Government Registered" only, with no "licensed" claim until a licence number can be shown. The website says 19 countries.
- **Not seen:** whether this text is on your live profile today.
- **Fix:** change "licensed" to "Government Registered" (or show the real licence number), and "15+" to "19", in the file and on the profile.

### A13-14 · Medium — A name search still shows old pages; two are dead

- **Found:** my searches for the business name returned pages from the old website. Two of them now show "Page not found": `/umrah-packagesdetails` and `/donate-and-apply-umrah-for-free`. The old About page `/mavensfly` now sends people to the Tours page.
- **Caution:** my search tool is a general web index, not Google itself. Search Console would show Google's own view. This belongs to the indexing specialist; I report it because I saw it.
- **Fix:** forward `/umrah-packagesdetails` to `/umrah-packages`, and `/mavensfly` to `/about`. Tell us whether the free-Umrah programme still exists.

### A13-08 · Low — The address is written six ways

- **Found:** it is always the same address. But the footer on 168 pages writes "Shaukat Ali Rd, Township Block 1 Sector B1", while the hidden business facts write "Shaukat Ali Road, Township, Block 1, Sector B1". The project's own rule says not to shorten "Road" to "Rd".
- **Fix:** one string everywhere a full address is shown.

### A13-13 · Low — The contact description promises social pages the site does not link to

- **Found:** the contact page's description in Google says "Facebook, Instagram and TikTok". There is no visible link to any of them on any page. There is also no email address anywhere on the site.
- **Fix:** add small social links to the footer and contact page, and an email address if you have one.

---

## What I recommend

### 1. One name, one address, one phone

**Phone — consistent. Nothing to fix.**

| Written as | Where | How often |
|---|---|---|
| +92 325 7359610 | Visible text | 502 times, 168 pages |
| tel:+923257359610 | Tap-to-call links | 388 |
| wa.me/923257359610 | WhatsApp links | 1,098 |
| +923257359610 | Hidden facts, main block | 167 pages |
| +92 325 7359610 | Hidden facts, city blocks | 24 pages |

**Address — one address, six ways of writing it.**

| Written as | Where | How often |
|---|---|---|
| …51-B Main Maulana Shaukat Ali **Road**, Township, Block 1, Sector B1 · Lahore · Punjab · 54770 | Hidden facts for Google | 169 times, 167 pages |
| …Shaukat Ali **Rd**, Township Block 1 Sector B1, Lahore 54770 | Footer, contact rows | 179 times, 168 pages |
| 3rd Floor, City Star Centre, Township, Lahore | Payment notes | 43 times, 24 pages |
| 3rd Floor, City Star Centre, Township. | Photo caption | 3 pages |
| …Road, Township (Block 1, Sector B1), Lahore 54770 | Lahore page question | 1 page |
| …Road / Township, Block 1, Sector B1 / Lahore 54770, Punjab, Pakistan | Lahore page office block | 1 page |

**Name — at least seven ways.**

| Written as | Where | How often |
|---|---|---|
| Mavens FLY — Travel and Tours | Logo; banner in the office photo | Every page header |
| MavensFLY Travel & Tours | Visible text | 1,008 times, 168 pages |
| MavensFly Travel & Tours | Page titles, share tags | 376 times, 168 pages |
| MavensFly Travel And Tours Pvt Ltd | Name given to Google; "Status" line | 206 times, 167 pages |
| MavensFly Travel And Tours (Pvt) Ltd | Lahore page | 1 |
| MavensFly Travel & Tours — <City> | City hidden facts | 24 pages |
| MAVENS FLY TRAVEL AND TOURS (SMC-PRIVATE) / … SMC PVT LTD | Bank account titles | 19 pages each |
| Mavens FLY Travel And Tours | Google profile name, per `docs/OWNER-TODO.md` | not seen by me |
| Mavensfly Travel and Tours | Public job-board profile | 1 |

**The single form to use everywhere — please confirm each line.**

- **Public name:** the name on your signboard and your Google profile. From the logo, the banner and the bank accounts this looks like **Mavens Fly Travel and Tours** (two words). The website text uses **MavensFLY Travel & Tours**. Pick one. My advice: follow the signboard and the Google profile, because they are the hardest to change. "MavensFLY" can stay as the logo style.
- **Legal name:** copy it exactly from your SECP certificate. The bank accounts suggest something like "Mavens Fly Travel And Tours (SMC-Private) Limited". Use it for the "Government Registered" line and the bank details.
- **Address:** `3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770, Pakistan` — once you confirm the building name (see A13-15).
- **Phone:** `+92 325 7359610`. Use `0325 7359610` only where a form refuses the international style.
- **Website:** `https://mavensflytravel.com`

Copy and paste these. Never retype them.

### 2. The corrected business facts for Google, field by field

This is the hidden block on 167 pages. Visitors never see it.

| Field | Today | Should be |
|---|---|---|
| Type | Travel agency | Keep. One block only. |
| name | MavensFly Travel And Tours Pvt Ltd | The one public name, once confirmed |
| legalName | Missing | The registered name |
| alternateName | MavensFly | MavensFly, MavensFLY, Mavens Fly |
| logo | `/logo.png` — broken | `/assets/logo.png` |
| image | Missing | Real office photos |
| telephone | +923257359610 | Keep |
| email | Missing | A business email, if you have one |
| address | Complete | Keep |
| geo (map point) | Missing | From your Google Maps pin, 5 or more decimals. You supply it; nobody should guess it. |
| hasMap (map link) | Missing | Your profile's Maps link |
| opening hours | Missing | Your real days and hours. Leave out if appointment only. |
| priceRange | Missing | Optional short text, e.g. the Umrah "from" prices already on the site |
| areaServed | "PK" | Country: Pakistan |
| sameAs (profiles) | Facebook, Instagram, TikTok | Keep; add the Google Maps profile link |
| makesOffer | 3 services | Keep |
| payment | Missing | "Bank transfer, Cash", currency "PKR" |
| foundingDate | Missing | Only after the start year is settled (A13-15) |
| Star ratings | None | **Never add.** Google does not accept a company's ratings of itself. |
| City pages' extra block | "Travel agency — <City>" | A "Service" offered to that city by the Lahore agency |

**Can be done now, nothing visible changes:** logo, image, areaServed, payment, and the city blocks.
**Waits for your answers:** name, legal name, map point, map link, hours, email, founding year.

### 3. Verdict on the city pages

**Would Google class them as doorway pages?** The eleven non-Lahore agency pages match Google's own description on three counts: they target cities and lead to one place; they are substantially the same page; and they sit outside the site's menus. Whether Google has already acted on them, I cannot tell — that needs Search Console. The twelve Umrah city pages are on the right side of the line, as long as they are linked into the site and what they promise is true.

| Pages | Verdict | Why |
|---|---|---|
| `/travel-agency-in-lahore` | **Keep and strengthen** | The one true local page. 37% of its text exists nowhere else. |
| `/travel-agency-in-<city>` × 11 | **Merge, then forward** | 88–94% repeated. Claims a local agency. Linked from nowhere. |
| `/umrah-packages/<city>` × 12 | **Keep, fix, link in** | Real travel facts per city. Honest about Lahore. 30–45% of each is found on no other city page. |

**The plan, in order**

1. **This week (small):** correct the wording on the 11 pages (A13-01) and the hidden data on all 24 (A13-03).
2. **Your decision:** merge each of the 11 agency pages into the Umrah page for the same city. Move the two or three lines that are not already there. Then forward the old address to the Umrah page automatically (a "redirect"), and take the 11 addresses out of the list of pages given to Google (the "sitemap").
3. **Link the 12 Umrah city pages into the site:** a block on `/umrah-packages` called "Departing from your city".
4. **Add one honest section:** "Cities we serve from Lahore" — how courier, WhatsApp and bank transfer work for someone in Karachi or Quetta.
5. **Confirm what the pages promise** (A13-12), then add real detail: the next group departure date, who collects documents.
6. **Never** create a Google profile, an address or a phone number for a city where you have no office.

If you would rather keep the 11 agency pages, each needs a true title and at least half its text unique and factual. That is more work for less return.

### 4. Google Business Profile checklist

I could not see your profile. Please open it and tick these off. Search your business name on Google while signed in to the Google account that owns it.

**First, confirm the basics**

- [ ] The profile exists and shows as verified.
- [ ] You know which Google account owns it. Add a second trusted person as manager, so one lost password cannot lock you out.
- [ ] There is only one profile. Search the name and the phone number on Google Maps. If a duplicate exists, ask Google to merge it.

**Make the details exact**

- [ ] **Name:** exactly as on your signboard. No city, no "Best Umrah", no keywords. Google can suspend profiles for that.
- [ ] **Category:** first category "Travel agency". Add others from Google's list only if true (the project plan names "Tour operator" and "Visa consultant").
- [ ] **Address:** the exact string above, with "3rd Floor". Drag the pin onto the building entrance.
- [ ] **Shared office?** If the office is on a shared or co-working floor, Google requires a permanent sign and your own staff there during the stated hours.
- [ ] **Service area:** add the cities or provinces you serve. This is the honest way to say "we serve Karachi". Never add addresses there.
- [ ] **Hours:** your real hours. If visits are strictly by appointment, Google says not to list hours — but then say so in the description. Add Eid and Ramadan hours.
- [ ] **Phone:** +92 325 7359610. Turn on WhatsApp chat if Google offers it.
- [ ] **Website:** `https://mavensflytravel.com/` (or the Lahore page). Choose one and keep it.
- [ ] **Opening date:** the true start year (see A13-15).

**Fill it with real content**

- [ ] **Description:** truthful, same facts as the website. Not "licensed" unless you show the licence number. "19 countries", not "15+".
- [ ] **Services:** Umrah packages, Umrah visa, visit visas, tours, air tickets, hotels, transport — with the same "from" prices as the site.
- [ ] **Photos:** at least ten real ones. The building from the road. The entrance and signboard. Reception. The team. Real groups, with their permission. Add a few each month.
- [ ] **Posts:** one a week (package, visa news, Ramadan dates).
- [ ] **Questions:** answer every question people post on the profile.

**Then tell us**

- [ ] Send screenshots of the profile, or add a manager, so the website can be made to match it exactly.
- [ ] Copy the profile's "Share" link (for the website's directions button) and the "Ask for reviews" link.

### 5. An honest review routine

Never buy reviews. Never write them yourself. Never ask staff or family. Google removes them, and customers can tell.

1. **Get the link.** In your Google profile choose "Ask for reviews" and copy the link.
2. **Ask every customer.** Two or three days after they return, or the day their visa arrives. Every customer, not only the happy ones — Google forbids picking.
3. **Use one short WhatsApp message.** For example: *"Assalam-o-Alaikum. Thank you for travelling with us. If you have two minutes, please share your honest experience on Google — it helps other families choose: [link]"*
4. **Offer nothing in return.** No discount, no gift, no refund for a review. That breaks Google's rules.
5. **Reply to every review within two days.** Thank the kind ones. Answer the unhappy ones calmly and offer to fix the problem. Never mention passport or booking details.
6. **On the website:** change the button on `/reviews` to "Review us on Google". Add "Read our reviews on Google". Show a customer's words on the page only with their written permission, with first name and city, unedited.
7. **Make the page findable:** link `/reviews` from the footer and the home page.
8. **Keep it steady.** A few real reviews every month are worth more than twenty in one week.

---

## Opportunities

- **A13-16 · Make the Lahore page your real local landing page.** Today only one page links to it. Link it from the home page, the contact page and the footer. Give it the map, hours, photos and reviews. Add true directions from Township, Johar Town, Model Town, Faisal Town and Garden Town. "Travel agency in Lahore" is the one local search you can really win.
- **A13-17 · Other maps and a few real directories.** My searches found no listing on any directory or map. After the name is settled: Bing Places, Apple Business Connect, then BusinessList.pk and two or three others from `docs/BACKLINKS.md`. One a day, pasted, identical. Add your building to OpenStreetMap. Never pay for bulk "directory submission".

---

## What I could not check, and what you would need to provide

| I could not check | Why | What is needed |
|---|---|---|
| Your Google Business Profile | No account access; Google Maps cannot be read by audit tools | Screenshots, or manager access |
| Where you rank on the map in Lahore | Not measured | Search Console, the profile's statistics, or a rank tracker set to Lahore |
| Your Facebook, Instagram and TikTok pages | Login wall or rate limit | Screenshots of each page's "About" details |
| Whether Google ignores or penalises the city pages | Not measured | Search Console access |
| The office itself: signboard, staffing, hours, parking | Only you know | Your answers and photos |
| Licence or registration numbers | Not verified. One public Punjab DTS file (a list of renewals, February 2026) has no entry containing "Maven". It is not the full register, so it proves nothing either way. | The number and the certificate, if you hold one |
| Google's own test of the hidden business facts | Needs a Google tool | Run the Rich Results Test after the fixes |
| Older versions of the website | The web archive was not reachable | — |

**Three things only you can settle (in the data file as "needs owner data")**

- **A13-10 · High — the Google profile.** Its state decides how much of everything else pays off.
- **A13-12 · Medium — what the city pages promise.** "Monthly group departures from Karachi with a group leader." "Local document collection." "Can you help in Pashto? Yes." A Quetta price of PKR 285,000 with a flight from Quetta. True or not? Keep what is true and add dates. Reword the rest.
- **A13-15 · Medium — facts that disagree in public.** The About page says "Trusted since 2014". Your job-board profile says "Founded Jan 2022". The site calls the building "City Star Centre" on Maulana Shaukat Ali Road. Other public pages describe a "City Star Shopping Centre" (or "Mall") on Peco Road / Model Town Link Road. I could not confirm it is the same building. One version must be used everywhere.

---

## Questions for the owner

1. What is the exact registered company name on your SECP certificate? What exact name is on your office signboard, and on your Google profile?
2. Is the Google Business Profile live and verified today? Which Google account owns it? How many reviews does it have? Please send screenshots.
3. What are the real office days and hours? Walk-in, or by appointment only? Is a person really on WhatsApp 24 hours a day?
4. Is your building the one others call "City Star Shopping Centre" on Peco Road / Model Town Link Road? What does Google Maps call it? What are the nearest landmarks, and where do visitors park?
5. In which year did the business start: 2014 or 2022?
6. Do you really run monthly group departures with a group leader from Karachi, Islamabad, Multan and Peshawar? Who collects documents in Karachi and Multan? Is there a Pashto speaker on the team? Is PKR 285,000 really available from Quetta?
7. Are you content to merge the eleven "travel agency in <city>" pages into the Umrah city pages, keeping only Lahore?
8. Do you have a business email to publish? Should the website link to your Facebook, Instagram and TikTok pages?
9. Does the free-Umrah-for-widows programme from the old website still exist?
10. Do you hold a DTS licence number, or another registration number, that can be shown?
11. Have Bing Places, Apple Business Connect or any directory listing been created already? Under which name?
12. Can you supply 6–10 real photos: the building, the entrance and signboard, reception, the team, real groups?

---

## Notes for the neighbouring specialists

Seen in passing, outside my lane:

- `/mavensfly` forwards first to an `http://` address before reaching `https://` (an extra hop) — technical SEO.
- Old-site addresses still in a web index return "Page not found" — indexing.
- The words "Live URL: /contact" show in the page's breadcrumb line on every page I opened — UI and content.
- `/book` pages show "Secure checkout" although no payment is taken online — conversion and trust.
- "10K+ Happy Travelers", "Trusted since 2014" and "24/7" are unproven claims — brand and content.
- The visa-application pages list a personal-name bank account beside the company accounts — trust and security.

---

*Data file: `docs/enterprise-audit/agents/13-local-seo.json` (17 issues: 5 High, 8 Medium, 2 Low, 2 Enhancement). Scripts, measurements, my own screenshots and the web-research log are in the scratch folder `agents/13`.*
