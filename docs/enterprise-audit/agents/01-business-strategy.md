# Agent 01 — Business Strategy & Model

MavensFLY Travel & Tours · audit date 2 December 2026 · written for the owner

Issue numbers (A01-01 …) match the data file `01-business-strategy.json`.

---

## The short version

**Your offer is clear and honest. The new website loses buyers between the offer and your office.**

Five things matter most, in this order:

1. **One form takes a passport and a payment receipt and tells nobody.**
   The Umrah visa form on `/visas/saudi-arabia-umrah` is linked from the footer of every page. A customer can pay PKR 32,000–55,000, upload the receipt, and see "Your application is with our team". Nothing was sent. (A01-01, Critical)

2. **Most enquiries leave no trace, and nothing is being counted.**
   Only the trip planner, three booking pages and 19 hidden visa pages save anything. Everything else just opens WhatsApp. The tracking box on the site is empty, so there are no visitor numbers at all. (A01-02, A01-03, A01-20)

3. **Ramadan is forecast to start on 8 February 2027 — 68 days away — and the Ramadan offer has problems.**
   Six monthly instalments would run to about June, long after the trip. Three hotel classes share one price. The "enrolment form" it mentions does not exist. (A01-04)

4. **Half the shop is hidden.**
   88 of 167 pages cannot be reached from the home page. That includes flights, hotels, transport, group tickets, Hajj, the trip planner, every visa country page and all four policies. (A01-06, A01-07)

5. **Proof and rules are weak exactly where money changes hands.**
   The refund policy tells customers it is "placeholder wording". The booking PDF says "not a live booking". The reviews page is empty. Claims such as "since 2014" and "10K+ travellers" have nothing beside them to check. (A01-08, A01-09, A01-11)

The good news: the prices, the honest tone and the back office are real strengths. Most fixes above are small. Several use code that is already written.

---

## What I looked at

- The visible text of every offer page (Umrah, Ramadan, Hajj, visas, tours, flights, hotels, transport, group tickets, services, policies).
- What each button and form really does. I read all 15 script files on the site and listed which pages load which.
- I tried the forms myself on the **local copy** of the site (never the live one): contact, home enquiry, Umrah visa, trip planner, booking, visa hub, sign-in.
- I walked the local copy from the home page to see which pages a visitor can reach by tapping.
- Your own plans in this repository: `docs/OWNER-TODO.md`, `docs/SEO-PLAN.md`, `docs/ARCHITECTURE.md`, `docs/COMPLIANCE.md`, `docs/PROPOSALS/`, `README.md`.
- The evidence already measured: page inventory, live checks, speed-test logs, screenshots.
- Public sources for the 2027 calendar (listed at the end, with dates and search phrases).

My test scripts and screenshots are in
`/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/01`.

---

## The business in plain words

### Who buys (as the site presents it)

- **Umrah pilgrims across Pakistan.** Families and first-timers (Economy, 15 days). People short on time (Executive, 10 days). Comfort seekers (VIP, 8 days). Twelve departure cities are named.
- **Ramadan pilgrims**, including people who need to pay over time.
- **People who only need a visa.** Umrah visa only, or a visit visa (UAE, Turkey, UK, Schengen and others).
- **Holiday-makers.** Families, couples and honeymooners, on seven tours.
- **Ticket, hotel and transport buyers.** Individuals, and groups of ten or more (mosque groups, big families, company delegations).
- **People hoping for Hajj.** Information and a waiting list only.
- **Mentioned once, served by no page:** companies wanting credit (About page) and Pakistanis living abroad (the planner offers UK, USA/Canada and Gulf as departure points).

### How each line earns money — as far as the site shows

The site does not show margins and I have not seen your accounts. What it shows:

- **Umrah and tour packages:** one all-in price per person. Your margin is inside that price.
- **Visas:** a fee described as including your service fee.
- **Flights, group tickets, hotels, transport:** you quote a price. The site shows price bands, not your cut. (Your console has margin settings for supplier quotes.)
- **Hajj:** no income. The page says no Hajj packages are sold.

### The journey from first visit to paid booking

1. The visitor finds a page (from Google, social media or word of mouth — not measured).
2. They read a price and tap WhatsApp, call, or fill a form.
3. **Staff reply by hand** with a plan and a confirmed price.
4. The customer pays by bank transfer and sends the receipt, or pays cash at the Township office.
5. **Staff check the payment by hand.**
6. The customer sends passport, CNIC and photo (upload or WhatsApp). **Staff collect and check them by hand.**
7. **Staff file the visa and book flights, hotels and transport by hand.**
8. Confirmation goes out on WhatsApp. The customer can follow six stages on the Track page.
9. Travel, with help on WhatsApp.
10. Afterwards, a review request — **by hand**, and the reviews page is empty today.

Also manual: typing WhatsApp enquiries into the console, and changing any price on the website (a developer must edit dozens of files — A01-10).

---

## Service lines at a glance

"Hidden" means a visitor cannot reach the page from the home page.

| Service | Page(s) | Price shown? | How to buy | Is the enquiry saved? | Missing |
|---|---|---|---|---|---|
| Umrah packages | `/umrah-packages`, 3 package pages, 7 duration pages, 12 city pages (hidden) | Yes: from PKR 285,000 / 425,000 / 695,000 per person, four sharing | Booking form or WhatsApp | Only if the booking form is finished, which needs a receipt or a cash promise | Departure dates, double/triple prices, "confirm price first" option, link to terms |
| Ramadan Umrah 2027 | `/ramadan-umrah-packages-2027`, `/ramadan-offer` | Yes: ranges PKR 450,000–1,200,000+; instalment offer PKR 550,000 | WhatsApp only | No | A booking form, dates and seats, workable instalment terms, a menu link |
| Umrah visa only | `/visas/saudi-arabia-umrah`; `/apply-visa/saudi-arabia-umrah` (hidden) | Yes: PKR 32,000 / 38,000 / 55,000 | On-page form, or WhatsApp | **No — the on-page form saves nothing.** The hidden page does save | Fix the form (A01-01) |
| Visit visas | `/visas`; 19 country pages and 19 apply pages (hidden) | On country pages yes; the hub says "on enquiry" | WhatsApp from the hub | Only on the hidden apply pages | Links from hub to country to apply; one country list |
| International tours (7) | `/tours`, 7 tour pages | Yes: from PKR 235,000–475,000 | WhatsApp only | No | Dates, a booking button, a menu link |
| Flights | `/flights` (hidden) | Price bands | Form that opens WhatsApp | No — the number typed is discarded | A way to find the page; saving |
| Group tickets | `/group-tickets` (hidden) | No | Form that opens WhatsApp | No | Same |
| Hotels | `/hotels` (hidden) | Nightly price bands | Form that opens WhatsApp | No | Same |
| Transport | `/transport` (hidden) | Price bands | Form that opens WhatsApp | No | Same |
| Hajj | `/hajj-packages` (hidden) | Government prices only | WhatsApp "register interest" | No | Update for the closed window; a saved waiting list |
| Custom trips | `/plan` (hidden) | Not applicable | Five-step form, then WhatsApp | **Yes** | A link from the menu; remove the "Preview" note |

---

## The calendar: what should be on sale now

Today is Wednesday 2 December 2026. Dates below come from public sources (listed at the end). Moon-dependent dates can move by a day.

| Date | What | Days from today |
|---|---|---|
| Mon 8 Feb 2027 | Ramadan expected to begin | 68 |
| About 28 Feb – 9 Mar | Last ten nights of Ramadan | 88–97 |
| Tue 9 Mar 2027 | Last day Saudi Arabia issues Umrah visas this season; Eid al-Fitr 9 or 10 March | 97 |
| Tue 23 Mar 2027 | Last day to **enter** Saudi Arabia for Umrah | 111 |
| Wed 7 Apr 2027 | All Umrah pilgrims must have left | 126 |
| About Sat 15 May 2027 | Day of Arafah (Hajj) | 164 |

What this means for selling:

- **Now to early February: Ramadan is the product.** Your own Ramadan page says to book "October to December 2026". December is the last month of that window. Ramadan should lead the home page and the menu now. Today it is one section of the home page, and the instalment offer is one link deeper.
- **February to 23 March: "last Umrah departures of the season."** No page mentions that the season ends.
- **Late March to after Hajj: no Umrah arrivals.** For about ten weeks your main product cannot travel. Tours, visit visas and tickets must carry the business, and next season's Umrah can be pre-sold. Eid al-Fitr (about 9–10 March) and the summer holidays are the natural tour dates.
- **Hajj 2027 is closed for selling.** Your page says the government quota was reported full in September and gives a private-scheme deadline of 30 November. Press reports say 20 November. Either way it has passed (A01-12).
- **New Year is 30 days away.** 37 page titles say "2026" (A01-13).
- One more point to confirm with your Saudi partner: a travel-industry summary (Wego, updated 8 Sep 2026) says an Umrah visa must now be used within 30 days of issue, and hotel and transport must be booked before the visa is issued. Your own compliance notes say something similar. If so, January will be a crush for the visa desk, and every "visa only" customer also needs a hotel and transport — two pages that are hidden today.

---

## What is working — keep it

- **Prices are published, and the basis is stated.** Umrah, tours, Ramadan bands, visa fees, hotel, transport and flight bands. This is more open than "call for price".
- **The site refuses to over-promise.** "No hotel name is promised on this page." "Explainer only — no Hajj packages sold here." "Representative photo." This tone suits a market where people fear being cheated.
- **WhatsApp-first buying matches how your customers buy.** Product buttons open WhatsApp with the product and price already written (166 different messages).
- **The trip planner is a good form**, and the only enquiry form that saves to your console with a source.
- **The hidden apply-visa pages use the right model:** send the request first, pay after the quote.
- **A real back office exists:** leads with source and campaign, bookings, invoices, supplier quotes, staff alerts and a customer tracker.
- **A Ramadan 2027 page is live**, with dates that match public forecasts.
- **The Hajj page is honest**, and its quota figures match press reports.
- **The payment-safety wording is right:** payments only to the listed accounts; bank details never change by call or message.
- **The site is up and consistent.** All 167 routes answer correctly.
- **Deep supporting content:** 26 guides, 20 destination guides, 24 city pages.
- **The Track page** explains progress in six plain stages.

---

## What is wrong (verified)

### Critical

**A01-01 — The Umrah visa form saves nothing.**
Page: `/visas/saudi-arabia-umrah`. The page loads none of the scripts that talk to your database. I filled it in on the local copy: it showed a reference number and "Your application is with our team". No message, no file and no record went anywhere. The reference is a random number made on the customer's phone, so the Track page cannot find it.
*Fix:* connect the form to the saving routine the apply-visa pages already use. Until then, swap the form for a link to `/apply-visa/saudi-arabia-umrah`. Ask your team today whether anyone has "applied on the website and heard nothing", and check the bank statements for unexplained transfers of PKR 32,000 / 38,000 / 55,000.

### High

**A01-02 — Most enquiry routes leave no record.**
148 of 174 files load no saving script. The contact page promises "every enquiry gets a reference"; the contact form creates none. The flight, hotel, transport and group-ticket forms ask for a WhatsApp number and then discard it. The home form asks for no number at all. 875 of 1,098 WhatsApp links open a blank chat, including the main home-page button.
*Fix:* add a number field to the two general forms and switch saving on (the code is written). Load the saving script on the four service pages. Make the contact form keep its promise. Give every WhatsApp button a first line naming the page.

**A01-03 — No visitor data is being collected.**
The tracking container on the site (Google Tag Manager) is empty: no Analytics tag, no Ads tag. In 34 recorded page loads the live site never contacted Google Analytics. Your to-do list says tracking is live; that was the old site.
*Fix:* one short job in Tag Manager with your Google login.

**A01-04 — The Ramadan instalment offer does not fit the calendar.**
"40% now, the rest in 6 monthly instalments." Enrol today and the last instalment falls around June. The trip ends by about 28 February. So about PKR 220,000 per pilgrim would be owed after they come home — or the promise cannot be kept. Also: 3-, 4- and 5-star are all PKR 550,000; the page mentions an "enrolment form" that is not there; only one page links to the offer.
*Fix:* you decide the real terms (last enrolment date, payment dates, balance cleared before ticketing, a price per hotel class). Then the page is rewritten with dates and linked from the home page.

**A01-05 — "Book this package" wants a receipt before any price is confirmed.**
The site promises the price is confirmed before you pay. The booking form shows "Total payable" (starting price × travellers — PKR 1,140,000 for four) and will not submit without a payment receipt or a cash promise. Nothing is saved until the last step, so anyone who stops leaves no trace. The button "Request a quote — free, no obligation" leads to this same payment form.
*Fix:* add "Send my request — confirm the price first" as the default choice, as the visa pages already do. Save the number at step 1.

**A01-06 — 88 of 167 pages cannot be reached from the home page.**
The menu, footer and bottom bar link to six places: Umrah Packages, Visas, the Umrah visa page, Track, FAQ, Contact. Flights, hotels, transport, group tickets, Hajj, the planner, About, reviews, the city pages, the visa country pages and the policies have no path. The home page's "Flights →" opens WhatsApp, not the flights page.
*Fix:* add the missing services and pages to the menu and footer; point home-page cards at their pages.

**A01-07 — The visa hub hides fees the site already publishes.**
The hub says fees are "confirmed on enquiry" and lists every country twice. The country pages hold fee tables (UAE 30-day adult: PKR 27,000). No page links to the apply pages. The two country lists differ. The UAE page's headline "From PKR 10,000" is the child rate.
*Fix:* hub card → country page → apply page, with the adult fee shown.

**A01-08 — The policies call themselves placeholders.**
All four policy pages open with a box saying the wording is "placeholder wording for the owner to review with counsel". They are linked only from each other. The refund policy does not cover instalments. No complaints route is stated.
*Fix:* final wording signed off by you and a lawyer; links in the footer and beside every payment button.

**A01-09 — Builder's notes are shown to customers.**
The planner ends with "nothing is saved in this preview". The booking PDF ends with "Preview copy - not a live booking." The sign-in page says sign-in "is not connected". 166 pages show "Live URL: …" in the breadcrumb.
*Fix:* delete them. Small job.

**A01-10 — Prices are typed by hand into 45+ files.**
The Economy price appears 204 times in 45 files. Your console's Packages editor no longer changes the website, although your to-do list says to change prices there. No price carries a date.
*Fix:* one price file that feeds every page; later connect it to the console.

**A01-11 — Trust claims have no proof beside them.** *(needs your information)*
"Trusted since 2014", "10K+ Happy Travelers", "24/7", "Government Registered" — I could verify none. No licence or registration number appears anywhere. The reviews page is empty, and the empty block also sits on the FAQ page.
*Fix:* publish the numbers you hold; keep only figures you can evidence; start collecting reviews after every trip.

### Medium

**A01-12 — The Hajj page is past its own deadline.** It still says to register "now rather than after that window closes". The About page says you "specialize in Umrah & Hajj packages" while the Hajj page says none are sold.

**A01-13 — Dates about to go stale.** 37 titles say 2026. The Ramadan page says to book "October to December 2026".

**A01-14 — Pages contradict each other on what is included.** The cost page says breakfast is included in Economy; the package pages list meals as not included. VIP is "five-star Haram-view" on one page and "no hotel promised" on another. 11 cities or 12. Groups of 9–10 or 10.

**A01-15 — Personal accounts at checkout.** Customers see two company accounts and two "Owner's accounts" and are told to transfer to any. Your payment page says "official company account".

**A01-16 — One phone number carries everything.** 1,098 WhatsApp links and 388 call links go to one number. There is no email, no office hours and no map link. The home page says "walk in"; the Lahore page says "by appointment".

**A01-20 — Lead source is unreliable.** The script that records where a visitor came from runs on only 26 pages, and bookings carry no source at all. Your console's campaign reports therefore cannot say which channel sells.

---

## What I recommend — the eight levers I would pull first

1. **Stop losing the buyers you already have.** Fix the Umrah visa form (A01-01). Make every form save before WhatsApp opens (A01-02). Let people request a booking without paying first (A01-05). Remove the builder's notes (A01-09).
   *Evidence:* only 4 kinds of page save anything; one form saves nothing while showing a reference.

2. **Sell Ramadan properly for the next ten weeks.** Decide the instalment terms, put dated departures and seats on the Ramadan page, and lead the home page and menu with it (A01-04, A01-17).
   *Evidence:* Ramadan starts in 68 days; the offer is one link deep and cannot be honoured as written.

3. **Put the whole shop in the window.** Add Tours, Flights and tickets, Hotels and transport, Ramadan, Plan my trip, About, Reviews and the policies to the menu and footer (A01-06).
   *Evidence:* 88 of 167 pages are unreachable from the home page.

4. **Open the visa counter.** Show fees on the hub, link to the country pages, and send people to the apply pages (A01-07).
   *Evidence:* fees for 15 destinations and 19 working application pages already exist, with no visitors.

5. **Switch the meters on.** Add the Analytics tag and WhatsApp-tap tracking (A01-03). Record the source on every enquiry and booking (A01-20). Start the weekly scorecard below.
   *Evidence:* empty tag container; source capture on 26 pages.

6. **Show proof.** Licence and registration numbers beside the badge, real reviews with permission, final policies (A01-11, A01-08).
   *Evidence:* empty reviews page; "placeholder" notice on four policies.

7. **Give tours dates and a booking button.** (A01-18)
   *Evidence:* seven tours with prices, none with a date or a form; the booking form already supports tours.

8. **Raise the value of each booking.** Double and triple room prices, priced extras, a route for groups and companies (A01-19).
   *Evidence:* every price is "four sharing"; families of three are sent to WhatsApp for a price.

Smaller recommendations:

- Make price changes a ten-minute job (A01-10) before Ramadan prices start moving.
- Fix the Hajj page, the 2026 dates and the contradictions in one content pass (A01-12, A01-13, A01-14).
- Decide on the personal accounts (A01-15).
- Put more than one person and more than one route behind the WhatsApp number (A01-16).

---

## Opportunities

- **A01-17 — Run the site to the season calendar.** Ramadan now; "last departures" until 23 March; tours and visas through the gap; post-Hajj and summer Umrah pre-sold. Publish the monthly group departure dates your Lahore page mentions.
- **A01-18 — Bookable, dated tours** for Eid and the summer holidays.
- **A01-19 — A price ladder and extras**, and one page for groups and companies.
- **A Hajj 2028 waiting list** with a saved form (part of A01-12).
- **Hotel and transport for every visa-only customer**, if the new visa rules are as reported (see the calendar section).

---

## Business risks visible on the site

- **Money received with no record** — the Umrah visa form (A01-01).
- **Credit given after travel** — the instalment offer as written (A01-04).
- **Prices that can go stale** — every price is hand-typed with no date: three Umrah prices, seven tour prices, Ramadan ranges, visa fees for 15 destinations, flight, hotel and transport bands, and the government's Hajj prices (A01-10).
- **Dated statements** — the Hajj deadline, "October to December 2026", 37 titles with 2026 (A01-12, A01-13).
- **Claims you must be able to stand behind** — "since 2014", "10K+", "24/7", "Government Registered", "as a registered travel company we file your Nusuk application", "monthly group departures", "same-day quote", "verified usually same day" (A01-11).
- **Policy gaps** — placeholder notice, no instalment terms, no complaints route, policies unreachable (A01-08).
- **Personal accounts beside company accounts** (A01-15).
- **Single points of failure** — one phone number; one developer for any price change; a console the website barely feeds (A01-16, A01-10, A01-02).
- **Licences** — the questions in `docs/COMPLIANCE.md` are still open (A01-11).
- **The season** — Umrah entry closes on 23 March 2027 and the site does not plan for it (A01-17).

---

## The numbers to watch every week

| Number | Can you get it today? | What is needed |
|---|---|---|
| Website visits and top landing pages | No (Cloudflare may show visits) | Analytics tag — A01-03 |
| WhatsApp taps and phone taps, by page | No | Click tracking — A01-03 |
| New enquiries by channel (WhatsApp, phone, walk-in, forms) | Only trip-planner enquiries reach the console | Forms that save, and staff logging every chat — A01-02 |
| Enquiries by service (Umrah, Ramadan, visa, tours, tickets) | Partly, for saved enquiries | Same |
| Time to first reply | No | WhatsApp Business statistics, or console timestamps |
| Quotes sent, and share of enquiries that become bookings | The console has this report, if enquiries are entered | Discipline |
| Bookings, booked value and average booking, by service | Console (bookings and reports) | — |
| Money received, and money still owed (instalments especially) | Console (invoices and payments), if used | — |
| Ramadan seats sold against target; days to Ramadan | Not on the site | A simple weekly count |
| Cost per enquiry and per booking, by channel | Not reliably | Source on every record, plus ad spend — A01-20 |
| Google reviews: number and average | Google Business Profile (your login) | — |
| Search clicks for Umrah, Ramadan and visa terms | Search Console (your login) | — |
| Refunds, cancellations, visa refusals | Console, if recorded | — |

I read the console's code; I did not see it with your data.

---

## What I could not check, and what I would need

- **Real numbers** — enquiries, bookings, revenue, margins, reply times. I would need read access to the console's reports or a monthly export, and a sample week of WhatsApp enquiries.
- **Google accounts** — Analytics, Tag Manager, Search Console, Business Profile, Ads. None is connected. I read only the public tracking file.
- **Whether live bookings arrive correctly** from the planner, booking form and apply pages. Testing would create real records, so I read the code only. One supervised test booking would settle it.
- **Licences, years in business, customer counts, reviews.** These are claims on the site. I would need the certificates and numbers.
- **The Hajj deadline.** Press reports say 20 November; your page says 30 November. I did not confirm with the Ministry.
- **How the WhatsApp number is staffed.**
- **Competitor prices and search demand.** Another specialist covers these; no paid keyword tool was available.

---

## Questions for the owner

1. Which registrations do you hold, with numbers: company registration (SECP), Punjab travel-agency (DTS) licence, IATA? Are you on the Ministry's approved Umrah list, or which approved operator files your visas and hotel contracts?
2. Are "since 2014", "10+ years", "10K+ happy travellers", "25+ destinations" and "24/7" accurate, and can you show evidence?
3. Ramadan instalment offer: what are the real terms? Last enrolment date, payment dates, must the balance clear before ticketing, what if a customer stops paying? Is the price truly the same for 3-, 4- and 5-star? How many seats?
4. Has any customer said they applied or paid for an Umrah visa on the website and heard nothing?
5. Do customers really pay into the two personal accounts? Do you want them on the website?
6. What is truly included in each Umrah tier — meals, hotel class and distance, transport, a coordinator?
7. What is your real refund practice, and who handles complaints?
8. How many enquiries a week come by WhatsApp, phone and walk-in? Who answers the number, how many people, during which hours? Is it WhatsApp Business?
9. Which lines earn the most profit — Umrah, visas, tickets or tours? What share of enquiries books, and what is a typical booking worth?
10. Which visa countries do you actually process? Are the published fees current?
11. Do you run fixed group departures (date, airline, seats)? May they be published?
12. Do you want Hajj as a product through a licensed organiser, or only as information and a waiting list?
13. Do you serve Pakistanis living abroad, and companies on credit?
14. Are WhatsApp enquiries typed into the console today? Is the console's Packages screen in daily use?
15. Do you advertise on Google, Facebook/Instagram or TikTok now, and how much a month?
16. Who can change the website today, and how long does a price change take?

---

## Sources for the calendar (web research, 2 December 2026)

Search phrases used: "Ramadan 2027 start date 1448 AH expected 8 February 2027"; "Hajj 2027 dates Day of Arafah 1448 AH expected May 2027 Eid al-Adha 2027"; "Umrah season 1448 last date Umrah visa issuance entry deadline before Hajj 2027 Saudi Ministry of Hajj and Umrah"; "Hajj 2027 Pakistan private scheme deadline 30 November 2026 extended Ministry of Religious Affairs".

- Ramadan and Eid 2027 forecast (UAE Astronomy Centre): Khaleej Times, 22 Aug 2026 — https://www.khaleejtimes.com/uae/ramadan-eid-al-fitr-eid-al-adha-2027-likely-dates ; The National, 9 Sep 2026 (updated 6 Oct) — https://www.thenationalnews.com/news/uae/2026/10/06/ramadan-2027-uae-dates-eid-al-fitr-holiday/
- Umrah season dates (Saudi Ministry of Hajj and Umrah, via Saudi Press Agency): Arab News, 17 May 2026 — https://arabnews.com/node/2643903/saudi-arabia
- Day of Arafah and Eid al-Adha 2027: Khaleej Times (above); Wego, updated 11 Aug 2026 — https://blog.wego.com/day-of-arafah-pakistan/
- Umrah visa rules this season (travel-industry summary, not an official page): Wego, updated 8 Sep 2026 — https://blog.wego.com/umrah-visa-new-rules/
- Pakistan Hajj 2027 quota and the private-scheme deadline of 20 November: Arab News, 4 Sep 2026 — https://www.arabnews.pk/pakistan/pakistan-sets-nov-20-deadline-to-select-and-pay-for-private-hajj-packages-3000305

All Islamic-calendar dates are forecasts until the moon is sighted.
