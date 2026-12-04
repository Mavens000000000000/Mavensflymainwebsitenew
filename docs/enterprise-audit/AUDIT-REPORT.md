# MavensFLY Travel & Tours — consolidated audit report

One report for the whole platform. Every finding below was raised by a named specialist from evidence in the project, then merged, ruled on and prioritised by the Chief Auditor. 16 of the 20 specialist reports have also been re-checked line by line by an independent skeptic; each finding says whether it has been.

## Read this first

The website is well built and honestly written. It is not yet doing its job, which is to bring you enquiries you can see and follow up.

Three things stand in the way. **Most enquiries leave no trace:** several forms save nothing, WhatsApp and call taps are counted nowhere, and the tracking container on every page is empty (M-003, M-004, M-027). **Customers cannot find what is already written:** the menus reach 7 of the 168 pages (M-017). **Google has not been read:** the site appeared in none of 24 test searches, and the last recorded look at Search Console was on 16 November, before the new site replaced the old one (M-020).

One finding is critical. The Umrah visa card on `/visas/saudi-arabia-umrah` takes a passport copy and a bank receipt, shows a reference number and saves nothing (M-001). You approved the repair as item A1 and it has been live since 3 December.

None of this needs a rebuild. Pages are complete before any script runs, nothing shifts on a phone, there is no broken link on 168 pages and the three core Umrah prices agree everywhere. The work is to connect the forms and the counting, correct what customers can see is unfinished, and put proof beside the claims the site makes.

## What matters most

1. **A visa form that saves nothing.** Critical. A customer can pay, upload a passport and believe they have applied while your team receives nothing. Repaired and tested; approved by you as A1 and live since 3 December. (Findings: M-001)
2. **Booking and visa forms say “received” too early.** “Booking received!” and a reference appear before anything is saved. If the save fails or the connection stalls, nobody is told. That part is repaired, approved by you as A6 and live since 3 December. Still open: the same forms refuse photos over 600 KB, tick files of the wrong kind, and accept PDF receipts the staff console cannot open. (Findings: M-002, M-006, M-007, M-008)
3. **Enquiries that are never saved or counted.** The hotel, flight, group-ticket, transport and contact forms, and the Enquire panel on every page, keep nothing unless the visitor presses Send in WhatsApp. No visit, WhatsApp tap or call tap is counted, so you cannot see where customers come from. (Findings: M-003, M-004, M-027)
4. **Customers cannot find most of the site.** Before 3 December the menus and footer reached 7 pages, and 88 pages, including Hajj, flights, hotels and all four policies, could not be reached from the home page. On the visa page, 19 of 20 country cards opened WhatsApp instead of the country page that shows the fee. B2 and B5, live since 3 December, link every section and each visa card to its country page, so 111 of the 168 pages could be reached from the home page; since 4 December, when the new Umrah packages page (C2) links the 12 city pages, 135 can. (Findings: M-017, M-018, M-019)
5. **Customers can see that the site is unfinished or out of date.** Builder’s notes on 166 pages (repaired: A3 and A4, live since 3 December). All four policy pages open with a notice that their wording is a placeholder. 37 titles still say 2026. The Hajj page urges registration before a deadline that passed on 30 November. 11 visa pages give two prices for one visa, the UK page quotes a government fee that is out of date, and the Umrah visa pages answer the mahram question both ways. (Findings: M-011, M-012, M-015, M-049, M-048, M-160, M-159)
6. **Claims with no proof beside them.** “Government Registered” is on every page with no register or number named. “Since 2014” and “10K+ travellers” stand unproven. The reviews page is empty while all ten rival sites compared show reviews or a rating. Only you can supply the proof; nothing may be invented. (Findings: M-013, M-014)
7. **Google and Google Maps have not been read.** Nobody knows which pages Google holds today or where the site ranks, and the Business Profile could not be checked from outside. Both need your Google account. Until then every ranking statement would be a guess, so this report makes none. (Findings: M-020, M-021)
8. **Risks behind the scenes.** The database rules let a stranger set fields only staff should set. No backup of the customer database was found. The staff console’s automatic checks have failed on every change since 2 October. Prices are typed by hand into up to 45 files, the console’s price editor no longer changes the website, and campaign pages made in the console show “Page not found” on the public site. (Findings: M-029, M-030, M-031, M-034, M-033, M-158)
9. **Phones on slow data wait for the main picture.** Before the releases the main picture arrived in 3.9 to 7.0 seconds on a simulated slow phone, against a target of 2.5. Measured again on the live site after the releases of 3 December, it arrived in 2.2 to 3.7 seconds, and 9 of the 16 pages tested met the target. The 7 that did not opened with the heaviest photographs (the home photograph alone was 323 KB). Lighter versions of the same photographs went live on 4 December (S1 in design round 2). Measured again on the live site that afternoon, the main picture arrives in 1.8 to 2.6 seconds and 12 of the 16 pages meet the target (on the Hajj page the largest thing on the first screen is now its introduction text); the 4 that do not (the home page, the Umrah packages page, the booking form and the Ihram guide) miss it by 0.01 to 0.12 seconds. (Findings: M-024, M-023)

## Already working: keep it

- Every page is finished HTML before any script runs, so Google, AI tools and slow phones all receive the whole page.
- Nothing jumps while a page loads: layout shift measured 0 on all 168 pages on a phone.
- No broken link on 168 pages and no script error in normal use.
- Every page has its own title and description, names its official address and carries structured data.
- The three core Umrah prices are the same on every page, and prices are stated up front.
- Plain, honest writing on the Umrah, payment and guide pages, including the line that the office is in Lahore on the city pages.
- 298 question-and-answer rows on 74 pages: a lot of answer material is already written.
- The trip planner, the three booking pages and the 19 visa application forms are wired to save into your staff console.
- Accessibility scored 98 to 100 in the lab on all 16 pages tested.
- Tag Manager is installed once on every page and two clean events already fire after a real save. They need connecting, not rebuilding.

## Done and live

On 3 December you approved everything in the [approval pack](https://claude.ai/artifact/P3Wg7BS51LYBVf4t9tD3um) and gave the go-ahead to change the live site. It went out the same day in four steps, each compared with the reviewed release on the live site, file by file, before the next: a server rule at 11:32 Lahore time, the fixes at 11:37, the design at 12:01 and the repairs at 12:04. The site stayed up throughout. That evening you approved the second design round in the [round 2 pack](https://claude.ai/artifact/1Y4wdpsywc8uATzXGkWbUj), and on 4 December you gave the go-live: it went live at 5:29 pm Lahore time and was checked on the live site in the same way.

- **Invisible technical fixes** (Deployed). Live since 3 December (release 1). Eight commits covering eleven findings a visitor cannot see: security headers, one-step redirects, forms kept out of Google again, a correct sitemap, fonts served by your own site, the top picture loaded first. Every page was compared before and after at phone and desktop width: 334 of 336 views identical, the other 2 a repaired “&amp;”.
- **Six bugs visitors can see (A1 to A6)** (Deployed). Live since 3 December (release 1). One more fault was found and fixed in review: a booking that was saved could be reported as not sent if the visit counter failed, and a second press saved a duplicate. The six: the Umrah visa form that saves nothing; visa countries and guides listed twice; the “Live URL” note on 166 pages and a breadcrumb that could not be tapped; builder’s notes inside customer text; “Book now” removed from the three Umrah package cards by a script; and booking and visa forms that said “received” before anything was saved.
- **Five small repairs** (Deployed). Approved and live since 3 December (release 3). The 228 “Copy” buttons beside the bank details on the 19 visa application pages (0 worked, now all 228 do); the booking form’s Package list, which pointed the address bar at a page that does not exist; visa links on 15 destination guides that opened the wrong page; six old addresses that answered “Page not found”; and four enquiry forms that refused a number typed as +92.
- **The approved design (B1 to B5)** (Deployed). Live since 3 December (release 2); B1 as Option A. Home page first screen, menus and footer, proof strip and package cards, tours on phones, visa cards that link to the country pages, built on all 168 pages. Independent reviewers found a real fault in my prototype: the longer phone menu could not be scrolled on short screens, so WhatsApp and Call could not be reached. That and several smaller slips are corrected. On the approved screen sizes the built pages match the approved pictures pixel for pixel.
- **Email addresses on the visa forms** (Deployed). Found in the release review: all 19 visa application forms and the sign-in page refused an address with a dot before the @, such as first.last@gmail.com. Repaired, tested with 24 cases, approved by you and live since 3 December (release 3).
- **A dated note on the Hajj page** (Deployed). One line saying the 30 November deadline has passed, approved by you and live since 3 December (release 3). The page’s own text about the deadline is unchanged and still needs the facts from you.
- **Design round 2 (C1 to C7 and S1)** (Deployed). Approved by you on 3 December and live since 4 December (release 4): shorter inner-page banners with one clear button where it helps: mostly WhatsApp (‘Get a quote on WhatsApp’, ‘Apply on WhatsApp’ or ‘WhatsApp us’), ‘Start your application’ on the visa application pages and the Umrah visa page, and on six pages a button to the page’s own form (C1); the Umrah packages page with the three packages first (C2); WhatsApp and Call in one tap on phones (C3); easier reading on laptops (C4); price tables that fit a phone (C5); forms that fit the screen at every width checked, with 16 px fields so iPhones should no longer zoom, except one list on the visa forms (C6); package pages with the price where you look first (C7); and lighter files for 10 of the 12 photographs and both logos, where no script sets the picture (S1). The combined build went through three rounds of independent release checks. On the live site afterwards, all 186 changed files that visitors load were identical to the checked build, and the new server settings were in effect.
- **Four small repairs and the phone hint** (Deployed). Live since 4 December (release 4): the Copy label after a double tap, no “Copied” when nothing was copied, a stricter email check, and the “&amp;” in the Short Umrah page’s WhatsApp message; and on the four quick enquiry forms the hint “03xx xxxxxxx or +92 3xx xxxxxxx”, as on the booking form.

## What could not be checked

I say what I could not see instead of guessing. Each of these needs access or facts only you hold.

- **Google Search Console, Analytics, Business Profile, Ads, Bing and Clarity.** No account is connected to this session, so no ranking, click, visitor or indexing figure in this report comes from Google.
- **Real-visitor speed.** Google’s field data could not be retrieved and the Cloudflare dashboard was not open to me. Every speed figure is a lab test run from a cloud server, not a phone in Pakistan.
- **Search volumes and keyword difficulty.** Not reliably available without a paid tool or Search Console. None is quoted.
- **A real save into the database.** Submitting on the live site would create real records, and no staging site exists. Saving was tested on a local copy with the site’s own test switch.
- **Real phones.** Camera uploads, the iPhone keyboard and the hand-off to WhatsApp were tested in an emulated phone browser only.
- **Whether the site’s claims are true.** Registration, founding year, customer numbers, fees and visa rules are claims on the website. I verified none and invented none.
- **Cloudflare, Coolify and Firebase settings.** Read from the code and from outside only.
- **Parts 5, 6 and 7 of your master command** were not in the message I received: it went from Part 4 to Part 8. If they hold requirements, send them and I will fold them in.

## How this audit was done

First an evidence pack: every page listed with its title, links, forms and structured data; every address fetched from the live server; 34 speed tests on 16 live pages; all 168 pages opened in a real browser at phone and desktop width; a screenshot of every first screen.

Twenty specialists then audited one area each from that evidence and from the source code. Each finding had to quote the file and line it rests on, and a checker rejected any report whose quotations were not really in the files.

A second, independent reviewer then tried to disprove each specialist’s findings. 16 of the 20 reports have been through that re-check. Each finding says whether it has been.

As Chief Auditor I merged the 352 issues that survived into 187 findings, one per cause, set each priority and rejected or downgraded recommendations that were fashionable, unproven or outside the rules you set.

Nothing was clicked or submitted on the live site, no test touched the database, and no file of the live site was changed.

## Findings at a glance

| Priority | Master findings | Verified problems | Recommendations | Opportunities | Need owner information |
|---|---|---|---|---|---|
| Critical | 1 | 1 | 0 | 0 | 0 |
| High | 35 | 31 | 0 | 0 | 4 |
| Medium | 95 | 82 | 5 | 0 | 8 |
| Low | 41 | 19 | 20 | 0 | 2 |
| Enhancement | 15 | 0 | 0 | 15 | 0 |
| **Total** | **187** | 133 | 25 | 15 | 14 |

The 20 specialists reported 324 issues. Skeptics refuted 0, corrected 98, relabelled 33 and added 28 the specialists had missed. The Chief Auditor merged the 352 that survived into 187 master findings and set aside 0 (listed at the end with the reason).

## Index of master findings

| ID | Priority | Kind | Finding | Area | Effort | Your approval | State |
|---|---|---|---|---|---|---|---|
| M-001 | Critical | Verified | The Umrah visa form takes a passport and a payment receipt, shows a reference number and saves nothing | Lead capture and forms | M | yes | Fixed; live since 3 December 2026 (release 1, approval pack A1) |
| M-002 | High | Verified | Booking and visa forms say 'received' and show a reference before anything is saved; if the save fails or stalls, the customer is not told | Lead capture and forms | M | yes | Fixed; live since 3 December 2026 (release 1, approval pack A6) |
| M-003 | High | Verified | Hotel, flight, group-ticket, transport and contact forms never save the enquiry: it survives only if the visitor presses Send in WhatsApp | Lead capture and forms | S | yes | Not started |
| M-004 | High | Verified | The Enquire panel on every page asks for no contact detail and saves nothing; four taps are needed before staff hear anything | Lead capture and forms | M | yes | Not started |
| M-005 | High | Verified | 'Book', 'Enquire' and 'Request a quote' all open the booking form, which wants a bank receipt or cash before any price is confirmed | Lead capture and forms | M | yes | Not started |
| M-006 | High | Verified | Document and receipt uploads refuse any file over 600 KB, which rules out most phone-camera photos; the receipt has no other route | Lead capture and forms | M | yes | Not started |
| M-010 | High | Verified | After 'Check options', 'Continue on WhatsApp' can land below the screen on short phones and on desktop, so the tap seems to do nothing | Lead capture and forms | S | no | Not started |
| M-011 | High | Verified | Builder's notes are shown to customers: 'Live URL' on 166 pages, '(live SEO copy)' on 14 visa pages, 'nothing is saved' on the planner | Trust and accuracy | S | yes | Fixed; live since 3 December 2026 (release 1, approval pack A3/A4) |
| M-012 | High | Verified | All four policy pages (refund, terms, privacy, payment) say their wording is a placeholder, and the refund policy gives no amounts | Trust and accuracy | M | yes | Not started |
| M-013 | High | Needs | 'Government Registered' is on all 168 pages with no number or register named; 'since 2014', '10K+ travellers' and '24/7' are also unproven | Trust and accuracy | S | yes | Not started |
| M-014 | High | Verified | The site shows no customer review while all 10 rival sites compared show reviews or a rating; new reviews go to a private WhatsApp chat | Trust and accuracy | S | yes | Not started |
| M-015 | High | Verified | 37 page titles, 20 on-page headings and 5 questions still say '2026'; only 2 titles say '2027' and '© 2026' is typed into 168 footers | Trust and accuracy | M | yes | Not started |
| M-016 | High | Verified | Customer quotations and vouchers carry two phone numbers, a Gmail address and 'JazzCash / EasyPaisa' that appear nowhere on the website | Trust and accuracy | S | yes | Not started |
| M-017 | High | Verified | Menus reach only 7 pages: 88 of 167 pages, including Hajj, flights, hotels and all four policies, cannot be reached from the home page | Navigation and findability | M | yes | Fixed; live since 3 December 2026 (release 2, approval pack B2) |
| M-018 | High | Verified | Visa hub hides the fees the site publishes: 19 of 20 country cards only open WhatsApp and the 19 application forms have no link | Navigation and findability | M | yes | Fixed; live since 3 December 2026 (release 2, approval pack B5) |
| M-019 | High | Verified | Umrah packages page: 7 of the 10 'packages' are tours, the city filter does nothing and the first package is 1.6 phone screens down | Navigation and findability | M | yes | Not started |
| M-020 | High | Needs | The site never appeared in 24 searches on 2 Dec 2026, and no Search Console reading is on record since the site was replaced | Search: technical | S | yes | Not started |
| M-021 | High | Needs | The Google Business Profile could not be found or checked from outside: the owner must confirm it exists and complete the checklist | Local search | M | yes | Not started |
| M-022 | High | Verified | 11 'Travel agency in <city>' pages say MavensFLY is a local agency in cities where it has no office; 88-94% of their text is repeated | Local search | M | yes | Not started |
| M-023 | High | Verified | Photos are far bigger files than a phone needs: one size, JPEG only; the Kaaba banner is 323 KB on 33 pages | Speed | M | yes | Partly fixed, live since 4 December 2026 (release 4, design round 2 S1): lighter AVIF files for 10 of the 12 photographs and a phone-size Kaaba banner, with the JPEGs kept as the fallback. Still open: each photograph except the Kaaba banner comes in one size; on 34 pages the banner photograph is still the old JPEG: on 32 because a script also sets or draws that photograph (the 19 visa application pages, including the 323 KB Kaaba banner on the Saudi Umrah application, the three Umrah package pages, eight service pages, /news and /book/umrah-executive-10), as is the page's own package photograph on the booking pages, and on /hotels and /transport because the clock-tower and car photographs have no lighter file |
| M-024 | High | Verified | The top picture is marked 'load last' on 166 pages, and 9 home-page pictures below the first screen all load at once | Speed | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-026 | High | Verified | Home page first screen on a 360 px phone shows no price and no button, and the main button is dark navy on a dark photograph | Visual design | S | yes | Fixed; live since 3 December 2026 (release 2, approval pack B1) |
| M-027 | High | Verified | Nothing reaches Google Analytics or Google Ads: the Tag Manager container on every page is empty, so WhatsApp and phone taps go uncounted | Analytics and tracking | M | yes | Not started |
| M-028 | High | Verified | Trip-planner leads saved by the new site carry a source record the staff console cannot read: its lead panel code throws an error | Analytics and tracking | S | no | Not started |
| M-029 | High | Verified | Public forms write straight into the live database unchecked: a stranger could set status, price and the server's 'resend' switches | Security and reliability | M | yes | Not started |
| M-030 | High | Needs | No backup of the customer database was found; on the free plan Google's backup tools are not available | Security and reliability | M | yes | Not started |
| M-031 | High | Verified | The console's own checks have failed on every push since 2 October; changes go live anyway and database rules are not being published | Architecture and operations | M | yes | Not started |
| M-032 | High | Verified | No staging site exists, and the written deploy and rollback steps describe the old website | Architecture and operations | M | yes | Not started |
| M-033 | High | Verified | Price, bank-account and content editors in the staff console no longer change the public website | Architecture and operations | S | yes | Not started |
| M-034 | High | Verified | Each price is typed by hand into up to 45 files, and scripts silently overwrite the price written in the page | Architecture and operations | M | no | Not started |
| M-035 | High | Verified | Ramadan instalment offer: instalments run past the trip, three hotel classes share one price and the enrolment form does not exist | Business and offers | S | yes | Not started |
| M-036 | High | Verified | Umrah and Ramadan package pages name no hotel, distance, room-type price or date; 5 of 9 rival Umrah sellers show all of these | Competitors and positioning | M | yes | Not started |
| M-158 | High | Verified | Campaign pages built in the staff console (/promo/<name>) show 'Page not found' on the public site, though the console calls them live | Architecture and operations | M | yes | Not started |
| M-159 | High | Verified | Umrah visa pages contradict themselves: the mahram question is answered both ways, three visa lengths are unexplained and no rule is dated | Trust and accuracy | S | yes | Not started |
| M-160 | High | Verified | UK visa page quotes a government fee of GBP 115; gov.uk lists GBP 135 (6 months) and GBP 506 (2 years) | Trust and accuracy | S | yes | Not started |
| M-182 | High | Verified | Visa application forms and the sign-in page refuse an email address with a dot before the @, such as first.last@gmail.com | Lead capture and forms | S | no | Fixed; live since 3 December 2026 (release 3) |
| M-007 | Medium | Verified | Files of the wrong kind get a green tick, then are thrown away or saved empty when the booking is sent | Lead capture and forms | M | yes | Partly fixed, live since 3 December 2026 (release 1, approval pack A6): after a save the customer is told which documents were not attached, and a wrong kind of receipt is refused with the reason; a wrong kind of file still gets a tick when it is chosen |
| M-008 | Medium | Verified | The website accepts PDF receipts and documents, but the staff console can only open pictures | Lead capture and forms | S | no | Not started |
| M-009 | Medium | Verified | Error messages are broken on four forms: Contact, Track and the Umrah visa form show none; visa uploads show one before any file is chosen | Lead capture and forms | S | yes | Partly fixed, live since 4 December 2026 (release 4, design round 2 C6): on the visa application forms the lines 'larger than 600 KB' and 'Please attach your bank transfer receipt' now wait until they apply. The other missing error messages were not part of this change (the contact form still shows none for an invalid phone number or an empty field) |
| M-025 | Medium | Recommendation | On a phone, 152 of 167 pages show no enquiry button of their own on the first screen; on 68 the photo banner fills the whole screen | Mobile | M | yes | Not started |
| M-037 | Medium | Verified | Hotel, flight, group-ticket and transport forms reject a number typed as +92... and every overseas number | Lead capture and forms | S | no | Fixed; live since 3 December 2026 (release 3, small repairs) |
| M-038 | Medium | Verified | Booking, visa and enquiry forms accept values that cannot be right: 1.5 travellers, phone 0000000000, travel dates in the past | Lead capture and forms | S | yes | Not started |
| M-039 | Medium | Verified | After every 'Continue' the booking and visa forms jump to the top of the page, leaving the next step one to two screens below | Lead capture and forms | S | no | Not started |
| M-040 | Medium | Verified | All 228 'Copy' buttons for the bank details on the 19 visa application pages do nothing | Lead capture and forms | S | no | Fixed; live since 3 December 2026 (release 3, button repairs) |
| M-041 | Medium | Verified | Choosing a tour in the booking form's Package list moves the visitor to an address that does not exist | Lead capture and forms | S | yes | Partly fixed, live since 3 December 2026 (release 3, button repairs): the address no longer points at a missing page; whether tours can be booked online is the owner's decision |
| M-042 | Medium | Verified | The phone's Back button leaves the booking form and does not close the Enquire panel or the menu | Lead capture and forms | S | yes | Not started |
| M-043 | Medium | Verified | Booking form starts 1.9 screens down, a 'Download PDF brochure' button above it opens WhatsApp, and Back or a reload loses everything typed | Lead capture and forms | M | yes | Not started |
| M-044 | Medium | Recommendation | Payment step is 3.2 phone screens long: four bank accounts, then a 'send receipt on WhatsApp' note directly above a required upload box | Lead capture and forms | M | yes | Not started |
| M-045 | Medium | Needs | Not confirmed that a new booking or visa reference can be found on the Track page, although the result screens send customers there | Lead capture and forms | S | yes | Not started |
| M-046 | Medium | Verified | The most prominent WhatsApp buttons open an empty chat: 678 of 1,098 WhatsApp links carry no message or page name | Lead capture and forms | S | yes | Not started |
| M-047 | Medium | Verified | On /umrah-packages a script deletes the 'Book now' button from the three Umrah package cards | Lead capture and forms | S | yes | Fixed; live since 3 December 2026 (release 1, approval pack A5) |
| M-048 | Medium | Verified | 11 visa pages give two prices for one visa: a fee table, then a different range in the text and in the answer block below it | Trust and accuracy | S | yes | Not started |
| M-049 | Medium | Verified | Hajj page still urges registration before a 30 November 2026 deadline that has passed, and its title promises packages it does not sell | Trust and accuracy | S | yes | Partly fixed, live since 3 December 2026 (release 3): a dated note on the page says the 30 November deadline has passed; the page's own text, its title and two answers still state the old deadline and need the owner's facts |
| M-050 | Medium | Verified | Pages contradict each other on what the price includes: meals, VIP hotels, 11 or 12 departure cities, group size | Trust and accuracy | S | yes | Not started |
| M-051 | Medium | Verified | Customers are told to pay into two personal 'Owner's accounts' although the payment page says 'official company account' | Trust and accuracy | S | yes | Not started |
| M-052 | Medium | Verified | The privacy page says receipts are seen 'only by our verification team'; every staff login with booking access can open them | Trust and accuracy | M | yes | Not started |
| M-053 | Medium | Verified | The Sign In / Create account page is live but not connected: it answers 'Preview: sign-in is not connected in this preview' | Trust and accuracy | S | yes | Not started |
| M-054 | Medium | Verified | The business name is written at least seven ways: the logo and bank accounts say 'Mavens Fly', the website 'MavensFLY' or 'MavensFly' | Trust and accuracy | S | yes | Not started |
| M-055 | Medium | Needs | Public facts disagree: founding year (2014 on the site, 2022 on a job board) and the office building's name and road | Trust and accuracy | S | yes | Not started |
| M-056 | Medium | Needs | City pages promise local operations (monthly Karachi departures, local document collection, Pashto help) only the owner can confirm | Trust and accuracy | S | yes | Not started |
| M-057 | Medium | Verified | No written brand or writing rules: the tagline is on only 3 pages, six service lines describe the company, and About uses a different voice | Trust and accuracy | S | yes | Not started |
| M-058 | Medium | Verified | A script lists every visa country and every guide twice: /visas shows 40 cards for 20 countries and /faqs shows 52 guide rows for 26 | Navigation and findability | S | yes | Fixed; live since 3 December 2026 (release 1, approval pack A2) |
| M-059 | Medium | Verified | The 'keep out of Google' rule on 23 form pages (19 visa forms, 3 booking forms, sign-in) was lost in the move to the new site | Search: technical | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-060 | Medium | Verified | sitemap.xml is an unchanged copy of the old site's file: all 133 dates are older than the pages, and nothing regenerates it | Search: technical | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-061 | Medium | Verified | Five old addresses that the previous site redirected (three Umrah, two promotion) now return 'Page not found' | Search: technical | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-062 | Medium | Verified | Six old-site addresses return 'Page not found' with no redirect: two a web index still lists and four country visa pages | Search: technical | S | no | Fixed; live since 3 December 2026 (release 3, small repairs) |
| M-063 | Medium | Verified | The company logo address in the hidden business data of all 167 pages returns 404 | Search: technical | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-064 | Medium | Verified | On 64 pages, including the home page, the share-preview tags print '&amp;' instead of '&' | Search: technical | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-065 | Medium | Verified | /services and its 8 short rate-card pages repeat the real service pages and sit outside the sitemap and the link structure | Search: content and keywords | S | yes | Not started |
| M-066 | Medium | Verified | Five pages compete for 'Umrah visa from Pakistan'; the most complete one has no links to it, and two pages disagree about the mahram rule | Search: content and keywords | M | yes | Not started |
| M-067 | Medium | Verified | Three Umrah products are spread across ten competing pages; the 5-day and 7-day pages are the same page with one digit changed | Search: content and keywords | M | yes | Not started |
| M-068 | Medium | Verified | Main headings on key pages are slogans or single words, and 32 page descriptions are cut off mid-word | Search: content and keywords | M | yes | Not started |
| M-069 | Medium | Verified | 24 city pages tell Google there is a separate travel agency called 'MavensFly Travel & Tours - <City>' | Local search | S | no | Not started |
| M-070 | Medium | Verified | The main business data given to Google lacks the map point, opening hours, a photo and a map link | Local search | S | no | Not started |
| M-071 | Medium | Verified | No map, no 'get directions' link, no landmarks and no parking note anywhere on the site | Local search | M | yes | Not started |
| M-072 | Medium | Verified | Opening hours are stated nowhere, and the site contradicts itself: 'walk into', 'by appointment', '24/7' | Local search | S | yes | Not started |
| M-073 | Medium | Verified | The Google profile text the owner was told to paste says 'licensed' and '15+ countries'; both conflict with the website | Local search | S | yes | Not started |
| M-074 | Medium | Verified | Two logo files weigh 129 KB to draw a 111x44 px logo, on every page, and are fetched before the banner photo | Speed | S | yes | Partly fixed, live since 4 December 2026 (release 4, design round 2 S1): the two logo files are lossless WebP copies, 71 KB together instead of 129 KB, at the same pixel size as before (568 and 1200 px wide, for a logo shown about 111 px wide on phones and 141 px on wider screens); right-sized logo files are still to do |
| M-075 | Medium | Verified | Fonts come through a Google stylesheet that blocks first paint on all 168 pages | Speed | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-076 | Medium | Verified | Scripts, styles and pictures are cached briefly under fixed names: returning visitors reload them, yet a change can take 24 hours to arrive | Speed | M | no | Not started |
| M-077 | Medium | Verified | On the 10 package pages the price bar covers the bottom navigation on phones and leaves a blank strip at the end of the page | Mobile | S | yes | Not started |
| M-078 | Medium | Verified | Booking form becomes wider than the phone screen from the Documents step: 26 px too wide on a 360 px phone, 66 px on a 320 px phone | Mobile | S | yes | Fixed; live since 4 December 2026 (release 4, design round 2 C6): measured in Chromium, the booking form no longer becomes wider than the screen (before: 66 px too wide at 320 px, 26 px at 360 px, 4 px at 390 px; now 0), and no page scrolls sideways at any width checked from 320 px; not yet tried on a real phone |
| M-079 | Medium | Verified | Every text box and drop-down uses 15 px text, the size at which iPhones zoom the page in when a field is tapped | Mobile | S | yes | Partly fixed, live since 4 December 2026 (release 4, design round 2 C6): text boxes and drop-downs are 16 px up to 900 px wide, the size at which iPhones are known not to zoom (not tried on an iPhone), except the visa forms' duration list, which stays 15 px because at 16 px the price's last digit was cut on some visa forms where 15 px shows it; on 10 of the 19 visa forms the price in that list is cut on narrow phones even at 15 px, an older problem |
| M-080 | Medium | Verified | More than half of everything tappable on a phone is under the 44 px finger size, and the smallest text on every page is 10 to 12 px | Mobile | M | yes | Partly fixed, live since 4 December 2026 (release 4, design round 2 C6 and C2): on phones and tablets the top-bar phone number, breadcrumb links, service-card links and stand-alone text links have finger areas of at least 44 px (C6), and so do the Umrah lengths on /umrah-packages (C2's new page). Not yet measured again: how many tappable things are still under 44 px; the 10 to 12 px text was not part of this change |
| M-081 | Medium | Verified | Price tables on Flights, Hotels and Transport run off the side of a phone with no sign that they slide; the price column is the one cut off | Mobile | M | yes | Not started |
| M-082 | Medium | Verified | Home page shows the seven tours as a table wider than the phone: the price column is off-screen | Mobile | S | yes | Fixed; live since 3 December 2026 (release 2, approval pack B4) |
| M-083 | Medium | Needs | Four things could only be judged on real phones: keyboard over the forms, camera uploads, iPhone zoom, and the home-screen install | Mobile | S | no | Not started |
| M-084 | Medium | Recommendation | The phone bottom bar offers 'Track' but no one-tap WhatsApp or Call, and the phone number is 12 px and scrolls away | Mobile | S | yes | Not started |
| M-085 | Medium | Verified | Footer text touches the left edge of the screen on phones and tablets on all 168 pages | Visual design | S | yes | Fixed; live since 3 December 2026 (release 2: the new footer keeps at least 16 px clear of both screen edges at every width) |
| M-086 | Medium | Verified | Text laid over the banner photographs falls below readable contrast on many pages, and a small blue label cannot be read on 40 | Visual design | M | yes | Not started |
| M-087 | Medium | Verified | Twelve stock photos carry 168 pages and some show the wrong place: Paris on the Umrah-visa guide, Istanbul on the Baku pages | Visual design | M | yes | Not started |
| M-088 | Medium | Verified | The only photo of the real business is washed out, with the office sign cut in half on five pages; the founder has no photograph | Visual design | M | yes | Not started |
| M-089 | Medium | Verified | One logo drawing serves every size: its second line is 5 px tall on phones and the browser-tab icon is a fragment of the plane | Visual design | M | yes | Not started |
| M-090 | Medium | Verified | Package page: one photograph for the whole page, itinerary lines cut off with '...', and the price shown five times | Visual design | L | yes | Not started |
| M-091 | Medium | Verified | Styling is not on a system: 20 text sizes on a phone and 4,667 inline style attributes in 191 variations across 168 pages | Visual design | L | yes | Not started |
| M-092 | Medium | Verified | Lead source is captured on only 26 of 168 pages and never on bookings, so the console cannot say which channel sells | Analytics and tracking | M | yes | Not started |
| M-093 | Medium | Verified | The new site's lead-source rules differ from the original: ad links with UTM labels but no click id are filed as 'Another website' | Analytics and tracking | S | no | Not started |
| M-094 | Medium | Verified | The same Tag Manager container and the old Google Analytics stream run on the staff console and two old hosts | Analytics and tracking | S | yes | Not started |
| M-095 | Medium | Needs | Free visitor and real-visitor speed figures already exist in Cloudflare and nobody has read them; the server's location is unknown | Analytics and tracking | S | yes | Not started |
| M-096 | Medium | Needs | Nine accounts could not be inspected (Analytics, Tag Manager, Ads, Search Console, Business Profile and others): what to check in each | Analytics and tracking | S | yes | Not started |
| M-097 | Medium | Verified | The public website sends none of the six standard browser-protection headers | Security and reliability | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-098 | Medium | Verified | The staff console's own pages are served with no security headers, while other pages on that server get them | Security and reliability | S | no | Not started |
| M-099 | Medium | Verified | Everything in the site repository is published: the server config file and the staging settings can be downloaded | Security and reliability | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-100 | Medium | Verified | Three old copies of the website are still online: on the staff address and on two Google addresses that still serve an old staff console | Security and reliability | M | yes | Not started |
| M-101 | Medium | Verified | The API server runs on an out-of-support Node version and has 18 known weaknesses in its building blocks | Security and reliability | M | no | Not started |
| M-102 | Medium | Verified | Anyone can send email that appears to come from @mavensflytravel.com: the domain has no DMARC record | Security and reliability | S | yes | Not started |
| M-103 | Medium | Needs | Staff access: accounts with no saved permissions can do everything, and two owner logins are master keys protected by a password only | Security and reliability | S | yes | Not started |
| M-104 | Medium | Verified | The customer's browser picks the booking reference and the time: references can clash, and a wrong phone clock can hide a booking | Security and reliability | M | yes | Not started |
| M-105 | Medium | Verified | No monitor in either repository watches the public website or its booking form; the only one checks the API a few times a day | Security and reliability | S | yes | Not started |
| M-106 | Medium | Verified | One WhatsApp number carries the whole business: 1,098 WhatsApp links and 388 call links, with no second line, email or stated hours | Architecture and operations | M | yes | Not started |
| M-107 | Medium | Verified | Passport scans and payment receipts are stored as text inside database records | Architecture and operations | L | yes | Not started |
| M-108 | Medium | Verified | The public website has no automated checks: every change goes live untested | Architecture and operations | M | no | Not started |
| M-109 | Medium | Recommendation | MavensFLY's headline promises are the same ones at least six Lahore rivals make; choose one position and build the proof for it | Competitors and positioning | M | yes | Not started |
| M-118 | Medium | Verified | FAQ page: 14 of 24 answers send the reader to another page, none has a link, and 'When is Ramadan 2027?' is not answered | AI and answer engines | S | yes | Not started |
| M-148 | Medium | Needs | Off its own website the company is nearly invisible: 5 searches found one job advert; list it on Bing, Apple Maps and real directories | Local search | L | yes | Not started |
| M-161 | Medium | Verified | No price, fee or processing time says when it was last checked: 50 price tables on 47 pages carry no date | Trust and accuracy | M | yes | Not started |
| M-162 | Medium | Verified | Rules and fees on 26 guides and 20 visa pages have no source, no visible date and no named author; no page links to an official site | Trust and accuracy | M | yes | Not started |
| M-163 | Medium | Verified | All 26 guides open with a slogan while the short answer sits in hidden data; none has a list, a table or a link in its text | AI and answer engines | M | yes | Not started |
| M-164 | Medium | Verified | No page states the company's facts in one place: name, what it sells, founding year, registration and who runs it differ or are missing | AI and answer engines | M | yes | Not started |
| M-170 | Medium | Verified | '19 countries' stands for two different lists: Oman, Sri Lanka, Vietnam and Cambodia have working application forms but are on no visa list | Trust and accuracy | S | yes | Not started |
| M-171 | Medium | Verified | Promises the team cannot always keep: 'never delays your visa' on 20 pages, 'answer within minutes' on 27, '24/7 human support' on 22 | Trust and accuracy | S | yes | Not started |
| M-172 | Medium | Verified | The document step takes one passport, one CNIC and one photo however many travellers are booked, and does not say whose | Lead capture and forms | S | yes | Not started |
| M-173 | Medium | Recommendation | The Umrah booking form never asks the month, departure city or room type that set the price, yet shows a 'Total payable' | Lead capture and forms | S | yes | Not started |
| M-174 | Medium | Verified | The security rules, the API and the deploy notes assume staff sign in with Google; the console offers only email and password | Security and reliability | M | yes | Not started |
| M-175 | Medium | Verified | Typing any customer's mobile number into Track shows their hotel, city, price and flight dates; no second fact is asked for | Security and reliability | S | yes | Not started |
| M-176 | Medium | Verified | A stranger can make Track tell any customer 'This request was cancelled', or show a made-up confirmed booking for any number | Security and reliability | S | no | Not started |
| M-181 | Medium | Verified | 15 destination guides link '<Country> visa for Pakistanis' to the general Visas page, not to the country page the link names | Navigation and findability | S | no | Fixed; live since 3 December 2026 (release 3, small repairs) |
| M-183 | Medium | Verified | Trip planner says 'Plan received' whether or not the plan was saved | Lead capture and forms | S | yes | Fixed; live since 4 December 2026 (release 4, design round 2 C6): the planner says 'Plan received' only after the plan is saved; if the save fails it says 'We could not send your plan' and points to the WhatsApp button, which carries the whole plan |
| M-184 | Medium | Verified | On desktop, reading text runs 100 to 160 characters a line on 96 of 167 pages, including every guide and policy page | Visual design | S | yes | Not started |
| M-185 | Medium | Verified | Health guide names 'the two required jabs'; the official Saudi document also requires COVID-19 proof for over-65s and other risk groups | Trust and accuracy | S | yes | Not started |
| M-186 | Medium | Verified | Tour pages do not say what the price buys: whether the visa fee is included, the hotel class, the room sharing or the day-by-day plan | Business and offers | S | yes | Not started |
| M-110 | Low | Verified | Keyboard and screen-reader gaps: closed pop-up panels are still reachable, open panels do not hold focus, errors are not announced | Lead capture and forms | M | no | Not started |
| M-111 | Low | Verified | A dozen small clarity and interaction defects: unlabelled Ramadan prices, a 'tap to copy' that does not copy, a menu that stays open | Lead capture and forms | S | yes | Not started |
| M-112 | Low | Recommendation | Track result uses hotel-desk wording ('tentative rate... confirming this with the supplier') that will confuse someone who booked a package | Lead capture and forms | S | yes | Not started |
| M-113 | Low | Verified | If the page script does not load, the menu button and every form go dead with no message | Lead capture and forms | S | yes | Not started |
| M-114 | Low | Recommendation | 25 of 29 phone-number boxes do not offer the visitor's saved number, and no form sets the keyboard's action key | Lead capture and forms | S | no | Not started |
| M-115 | Low | Verified | The empty Reviews and News pages are public and open to Google; hide them until there is real content | Trust and accuracy | S | yes | Not started |
| M-116 | Low | Verified | No email address or social links are shown on the site, although the contact description promises Facebook, Instagram and TikTok | Trust and accuracy | S | yes | Not started |
| M-117 | Low | Verified | The address is written six ways; the footer on 168 pages uses a shortened form | Trust and accuracy | S | yes | Not started |
| M-119 | Low | Verified | The six old-address redirects pass through an insecure http:// address first, and with a trailing slash they drop campaign tags | Search: technical | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-120 | Low | Verified | The Bing/Yandex fast-indexing key file (IndexNow) was not carried over to the new site | Search: technical | S | no | Fixed; live since 3 December 2026 (release 1, invisible fixes) |
| M-121 | Low | Verified | FAQ data for search engines on 16 pages describes 44 questions that do not appear anywhere on the page | Search: technical | M | yes | Not started |
| M-122 | Low | Recommendation | Every page also answers at three extra addresses (trailing slash, /index.html, double slash) instead of redirecting to the clean one | Search: technical | S | no | Not started |
| M-123 | Low | Recommendation | Head-tag tidy-up: one identical keywords line on all 167 pages, a 32-pixel favicon, one share image for every page | Search: technical | M | yes | Not started |
| M-124 | Low | Recommendation | Hidden data for search engines: only price, breadcrumb and business data can still earn a display; 84 FAQ and HowTo blocks earn nothing | Search: technical | S | yes | Not started |
| M-125 | Low | Recommendation | Home page and Umrah packages page chase the same phrase; the home title does not say 'Lahore' or 'travel agency' | Search: content and keywords | S | yes | Not started |
| M-126 | Low | Recommendation | No page is cached at Cloudflare: every page view makes a round trip to the origin server | Speed | S | yes | Not started |
| M-127 | Low | Verified | CSS and JavaScript are compressed at the weakest setting (gzip level 1) and never with Brotli | Speed | S | no | Not started |
| M-128 | Low | Recommendation | Scripts load as 4 to 12 separate non-deferred files; Tag Manager (115 KB) is the largest script on every page | Speed | S | no | Not started |
| M-129 | Low | Verified | Phone held sideways: the open menu cannot be scrolled, and the header and bottom bar cover 39-48% of the screen | Mobile | S | yes | Partly fixed, live since 3 December 2026 (release 2): the open phone menu scrolls inside itself, so every link can be reached on a sideways phone; the header and bottom bar still take much of a sideways screen |
| M-130 | Low | Verified | 15 destination pages squeeze 'Nearby destinations' into two columns on phones: place names are cut off | Mobile | S | yes | Not started |
| M-131 | Low | Verified | About 310 buttons, including 'Check options', 'Continue' and 'Submit', show in the phone's default font, not the site font | Mobile | S | yes | Fixed; live since 4 December 2026 (release 4, design round 2 C6: every button, text box, drop-down and text area uses the site typeface) |
| M-132 | Low | Verified | Smallest phones (320 px): the News headline is cut off at the edge and inner-page headlines run to four or five lines | Mobile | S | yes | Not started |
| M-133 | Low | Recommendation | iPhones with a notch: only the bottom bar keeps clear of the hardware; the top bar and sides do not | Mobile | S | yes | Not started |
| M-134 | Low | Recommendation | Tablets (768 px) get a working two-column layout with the phone menu and bottom bar; optional polish only | Mobile | S | yes | Not started |
| M-135 | Low | Verified | 'Get the MavensFLY app' gives only a home-screen shortcut: no install button, nothing works offline, and it promises a 'finder' | Mobile | S | yes | Not started |
| M-136 | Low | Recommendation | Home page is 15 phone screens long: the three package cards alone take about three screens | Visual design | L | yes | Fixed; live since 3 December 2026 (release 2, approval pack B3) |
| M-137 | Low | Recommendation | No WhatsApp button looks like WhatsApp: all use the same navy or outline style with no WhatsApp mark | Visual design | S | yes | Not started |
| M-138 | Low | Recommendation | The palette is one cool hue: every colour is navy or blue | Visual design | S | yes | Not started |
| M-139 | Low | Recommendation | The two analytics events that exist are thin: bookings and visa applications share one name and carry no value | Analytics and tracking | S | no | Not started |
| M-140 | Low | Recommendation | Outside code on every page: Tag Manager can run anything its users publish, including on the page that shows the bank accounts | Security and reliability | M | yes | Not started |
| M-141 | Low | Recommendation | No plan for a security problem: the security page has two unfinished owner tasks and no monitored contact | Security and reliability | S | yes | Not started |
| M-142 | Low | Recommendation | The API's per-visitor limits may be counting Cloudflare's address instead of the visitor's; needs one check | Security and reliability | S | no | Not started |
| M-143 | Low | Recommendation | Recommended: a small intake service between the public forms and the database | Architecture and operations | L | yes | Not started |
| M-144 | Low | Recommendation | Recommended: build images away from the server that serves customers, and pin the nginx version | Architecture and operations | M | yes | Not started |
| M-165 | Low | Verified | The fact sheet written for AI engines (llms.txt) was lost in the move and the plan still says it is live; no AI provider says it reads one | AI and answer engines | S | yes | Not started |
| M-166 | Low | Verified | robots.txt says 'answers allowed, training blocked', yet lets OpenAI's and Anthropic's training crawlers in and shuts Meta's out | AI and answer engines | S | yes | Not started |
| M-167 | Low | Needs | Cloudflare's AI-crawler switch cannot be seen from outside and has interfered before; all 12 test requests got in, but it needs one look | AI and answer engines | S | yes | Not started |
| M-168 | Low | Needs | Nothing measures AI visibility: what assistants say about MavensFLY, which AI crawlers visit and whether a chat sent a visitor are unknown | AI and answer engines | S | yes | Not started |
| M-169 | Low | Recommendation | Bing shows no sign of being set up: no ownership tag or file on the site; it is a five-minute import from Google Search Console | Search: technical | S | yes | Not started |
| M-177 | Low | Verified | The visa form drops an attached receipt if the payment choice is switched, then says the receipt is with the verification team | Lead capture and forms | S | yes | Not started |
| M-187 | Low | Verified | Headlines follow two styles: 102 of 167 page headings end in a full stop and 65 do not; 'Canada visa.' and 'Canada Visa' are both live | Visual design | M | yes | Not started |
| M-145 | Enhancement | Opportunity | Opportunity: keep the visitor's number from the first step of each form and add a one-box 'WhatsApp me back' to follow up drop-offs | Lead capture and forms | M | yes | Not started |
| M-146 | Enhancement | Opportunity | Opportunity: new pages customers search for (21-day Umrah, group departure dates, Umrah on instalments), each only if really offered | Search: content and keywords | L | yes | Not started |
| M-147 | Enhancement | Opportunity | Opportunity: make /travel-agency-in-lahore the real local landing page and link it from the home page, contact page and footer | Local search | M | yes | Not started |
| M-149 | Enhancement | Opportunity | Opportunity: make the next page open instantly by prefetching links when the visitor touches them | Speed | M | no | Not started |
| M-150 | Enhancement | Opportunity | Opportunity, later and only if adverts are run: send 'won' leads back to the advertising platforms | Analytics and tracking | L | yes | Not started |
| M-151 | Enhancement | Opportunity | Opportunity: the seven tours have prices but no dates, no booking page and no route except a WhatsApp chat | Business and offers | M | yes | Not started |
| M-152 | Enhancement | Opportunity | Opportunity: sell to the season calendar: Ramadan now, last Umrah entry 23 March 2027, then tours, then post-Hajj Umrah | Business and offers | M | yes | Not started |
| M-153 | Enhancement | Opportunity | Opportunity: publish double and triple room prices, priced add-ons, and a route for groups and companies | Business and offers | M | yes | Not started |
| M-154 | Enhancement | Opportunity | Opportunity: publish dated group departures with seats left; two rivals do | Business and offers | M | yes | Not started |
| M-155 | Enhancement | Opportunity | Opportunity: offer five key pages in Urdu; one rival has a full Urdu site | Business and offers | L | yes | Not started |
| M-156 | Enhancement | Opportunity | Opportunity: sell Umrah with a Turkey or Dubai stopover; rivals with the same product mix already package it | Business and offers | M | yes | Not started |
| M-157 | Enhancement | Opportunity | Opportunity: a 'how to check an Umrah agent before you pay' guide, answered with MavensFLY's own details | Competitors and positioning | S | yes | Not started |
| M-178 | Enhancement | Opportunity | Opportunity: answer this season's questions on existing pages: when the Umrah season ends, vaccination proof, 'can I still book Ramadan?' | AI and answer engines | M | yes | Not started |
| M-179 | Enhancement | Opportunity | Opportunity: make the cost page one dated 'Umrah from Pakistan: key facts' page built from the company's own prices and official sources | AI and answer engines | M | yes | Not started |
| M-180 | Enhancement | Opportunity | Opportunity: an eight-week writing plan to Ramadan: facts first, then Ramadan pages, packages, FAQ, visas, guides and About | Search: content and keywords | XL | yes | Not started |

## Critical priority (1)

### M-001 — The Umrah visa form takes a passport and a payment receipt, shows a reference number and saves nothing

- **1. Issue:** The Umrah visa form takes a passport and a payment receipt, shows a reference number and saves nothing
- **2. Affected page or component:** /visas/saudi-arabia-umrah — the 'Umrah Visas' link in the footer of every page and the home page's 'Umrah visa →' link (48 pages link to it in their content and 167 in their header or footer)
- **3. Responsible specialist:** Business Strategy & Model (Agent 01); UI/UX (Agent 03); Technical Architecture & System (Agent 05); Conversion Rate Optimization (Agent 15); Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** The page loads four scripts only (main.js, group-c.js, group-g.js, group-e.js: lines 318-321) and none of the database scripts (mf-*.js). A search of those four files finds no code that can send data anywhere (no fetch, XMLHttpRequest, sendBeacon or import). main.js lines 471-475 fill the reference with demoRef(), a random number made inside the visitor's own browser. Local run on 2 Dec 2026 at http://127.0.0.1:8188/visas/saudi-arabia-umrah (same files as live): I typed a test WhatsApp number, attached a passport image, attached a receipt image and pressed 'Submit application'. The screen showed 'MF-REQ-261202-2930 … Your application is with our team'. The browser made 0 requests to any other host, WhatsApp was not opened, and window.MF was undefined. evidence/LIVE.md records the live page as byte-identical to this file, and evidence/INVENTORY.md records that 48 pages link to this page in their content and 167 in their header or footer.
  - `site:visas/saudi-arabia-umrah/index.html:203` — "Your application is with our team. We confirm the fee tier in writing and file once payment is verified"
  - `site:visas/saudi-arabia-umrah/index.html:203` — "Your application reference — quote it on WhatsApp or on the Track page."
- **5. Current condition:** A visitor chooses a visa (PKR 32,000, 38,000 or 55,000), uploads a passport copy, is shown the bank accounts, pays, attaches the receipt and presses 'Submit application'. The page then shows a reference number and says the application is with the team. The form has stored nothing and sent nothing: no record in the staff console, no file. The reference exists only on the visitor's screen, so the Track page cannot find it. The office hears about it only if the customer separately taps the optional 'WhatsApp +92 325 7359610' button inside the bank-details box on the payment step.
- **6. Why it is a problem:** A customer can pay real money and believe the visa is being filed while the office knows nothing about it. The first the office hears is an angry message days later. In the Umrah market that looks like fraud, even though it is a website fault. Every such application is also a sale the team never got the chance to serve.
- **7. Recommended solution:** Owner chooses one of two fixes. A) Quickest and safest: replace the on-page form with a button to /apply-visa/saudi-arabia-umrah, which already saves the application, the documents and the receipt (visible change - approve a screenshot first). B) Keep the form and wire it to the database: the saving code in mf-visa.js is written for the apply page's field names, so it has to be adapted to this form and tested on the local copy before going live; keep the 600 KB file limit, because files are stored inside database records. Either way: ask the team today whether anyone has said 'I applied on the website and nobody replied', check the bank statements for unexplained transfers of PKR 32,000 / 38,000 / 55,000 since the new site went live, and afterwards keep one Umrah visa form, not two.
- **8. Priority:** Critical — Verified problem
- **9. Expected business benefit:** No customer pays and is then ignored. Every Umrah visa application reaches the team, and the reference the customer is given really works on the Track page.
- **10. Expected technical or SEO benefit:** One visa application path instead of two; the reference shown is the one stored in the database.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 1, approval pack A1)
- **Independent re-check:** 3 confirmed with corrections; 2 confirmed (of 5 specialist findings merged here)
- **Chief Auditor's ruling:** Five specialists reported this one defect independently; it is one finding. They disagreed on approval (three said none, two said owner decision): ruled owner-visual, because the fix that was built replaces the dead form with a button to the application form that does save, which a visitor sees. The only Critical finding: a customer can pay and believe they have applied while staff receive nothing.
- **Merged from:** A01-01 (Business Strategy & Model): Umrah visa application form takes a passport and a payment receipt, shows a reference number, and saves nothing; A03-01 (UI/UX): Umrah visa form shows 'Your application is with our team' and a reference number, but saves and sends nothing; A05-01 (Technical Architecture & System): Umrah visa form takes a passport and a payment receipt, shows a reference and saves nothing; the 19 forms that do save have no link; A15-01 (Conversion Rate Optimization): Umrah visa page form shows a reference and 'Your application is with our team' but sends and saves nothing; A18-03 (Analytics, Tracking & MarTech): Umrah visa 'Apply in three steps' form shows 'Your application is with our team' but sends nothing anywhere

## High priority (35)

### M-002 — Booking and visa forms say 'received' and show a reference before anything is saved; if the save fails or stalls, the customer is not told

- **1. Issue:** Booking and visa forms say 'received' and show a reference before anything is saved; if the save fails or stalls, the customer is not told
- **2. Affected page or component:** /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7 and the 19 /apply-visa pages
- **3. Responsible specialist:** Technical Architecture & System (Agent 05); UI/UX (Agent 03); Conversion Rate Optimization (Agent 15); Security & Reliability (Agent 17); Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Test on the local copy http://127.0.0.1:8188 using the site's own test hook, so nothing left the browser (script exp3.cjs, output exp3.out.json in my scratch folder). With a save that takes 4 seconds: straight after 'Submit booking' the page showed 'Booking received!' with reference MF-REQ-261202-3261 while 0 records had been written; when the save finished the reference on screen had changed to MF-REQ-261202-2153. With a save that fails: the page showed 'Booking received!' first and then went back to step 3 with 'Could not submit — please try WhatsApp.' With no database at all (any address that is not the production name): 'Booking received!' stays on screen and nothing is written. The code confirms the order: main.js shows the success screen with a 'demo' reference, and only afterwards mf-booking.js makes a second, different reference and starts the save. A document that fails to upload is ignored silently (mf-booking.js line 163). The visa flow does the same (group-e.js line 268, mf-visa.js line 158): on /apply-visa/uae with the same test hook the reference read MF-REQ-261202-9131 while saving and MF-REQ-261202-7409 afterwards (script exp7.cjs).
  - `site:assets/js/main.js:404` — "var ref=demoRef(), pr=bkPricing(), p=bkPkg();"
  - `site:assets/js/mf-booking.js:29` — "shows Done with a demo ref immediately. This module listens on the"
- **5. Current condition:** When a customer presses Submit, the page immediately says 'Booking received!' and shows a reference number. Only then does the save start. The save carries the receipt and up to three documents (each up to 600 KB) as text, about 3 MB in the worst case, so on a phone connection it can take a while. When it finishes, the number on screen is quietly replaced by a different one. If the save fails, the success screen is taken away and an error appears. If one document fails to upload, the booking still shows success.
- **6. Why it is a problem:** During the save the customer can copy the first number, tap 'Chat with us now' (the WhatsApp message carries the first number) or close the page. That number matches nothing in the staff console. If they leave before the save ends, there may be no booking at all, yet they were told it was received. Staff then spend time looking for a booking that does not exist, and the customer loses trust.
- **7. Recommended solution:** After Submit show 'Saving your booking…' and only show 'Booking received' when the database confirms. Make one reference before the save and never replace it. If a document does not upload, say so and offer retry or WhatsApp. If the save fails, keep everything the customer entered. On any address that is not the real site, say 'online booking is not available here — message us on WhatsApp' instead of a made-up confirmation. Add automatic browser tests for these cases using the test hook the site already has.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Every reference a customer holds exists in the staff console. No customer is told a booking was received when it was not.
- **10. Expected technical or SEO benefit:** The success screen is tied to the confirmed save; one reference per booking; failures are visible instead of silent.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Fixed; live since 3 December 2026 (release 1, approval pack A6)
- **Independent re-check:** 4 confirmed; 1 confirmed with corrections (of 5 specialist findings merged here)
- **Chief Auditor's ruling:** Five specialists tested the same fault from different angles (slow save, failed save, save that never finishes, quota exhausted); one fix covers all: show success only after the save is confirmed, with a time limit and a WhatsApp fallback. Kept at High, not Critical, because a normal save does succeed; it is the first High because a paying customer can be told 'received' when nothing arrived. Approval is for the new on-screen wording only.
- **Merged from:** A05-02 (Technical Architecture & System): 'Booking received!' and a reference number appear before the booking is saved; the number then changes; A03-02 (UI/UX): Booking and visa forms say 'received' with a reference before anything is saved; the number then changes, or the save fails unseen; A15-02 (Conversion Rate Optimization): Booking and visa forms say 'received' before anything is saved; the reference then changes and a failed save is hidden; A17-04 (Security & Reliability): On a weak phone signal or when the database refuses a save, the booking is lost while the page says 'received'; AQC-02 (Chief Auditor QC: functional flow testing): No time limit on saving: on a stalled connection 'Booking received!' and a made-up reference stay on screen for good

### M-003 — Hotel, flight, group-ticket, transport and contact forms never save the enquiry: it survives only if the visitor presses Send in WhatsApp

- **1. Issue:** Hotel, flight, group-ticket, transport and contact forms never save the enquiry: it survives only if the visitor presses Send in WhatsApp
- **2. Affected page or component:** /hotels, /flights, /group-tickets, /transport
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15); Business Strategy & Model (Agent 01); Technical Architecture & System (Agent 05); Analytics, Tracking & MarTech (Agent 18); Pre-rendering, SSR & Frontend Performance (Agent 06); UI/UX (Agent 03)
- **4. Actual evidence:** The saving code for exactly these four forms exists in assets/js/mf-enquiry.js, but that file is loaded on 26 pages and on none of these four (grep for 'assets/js/mf-enquiry.js' across the site). On each of the four pages window.MF is 'undefined'; they load main.js, group-c.js, group-g.js and group-e.js only. Playwright on the local copy with the site's test database hook installed: submitting each form with a valid number gave 'Your enquiry is ready.', 0 database writes, 0 analytics events and 0 network requests (agents/15/t08_service.cjs). evidence/LIVE.md marks all four pages '= repo: yes'. The database rules in this repository already allow public creation of enquiries. Fix proof, in the test browser only (nothing on disk changed): with the seven wiring scripts added to /hotels and /transport, a valid submit wrote one 'inquiries' record with the service and number and fired generate_lead. A second attempt with a number the form refused ('12345') was written too, so the saver needs a small guard before it is switched on (agents/15/t15_fixproof.cjs).
  - `site:assets/js/mf-enquiry.js:8` — "A. Service enquiry forms (group-c.js) — hotels, flights, group"
  - `site:assets/js/mf-enquiry.js:15` — "Written when Firebase is configured; generate_lead fires once"
- **5. Current condition:** The visitor fills in the form, types a WhatsApp number and taps the button. The site shows 'Your enquiry is ready' and a 'Continue on WhatsApp' button. If the visitor does not then press Send inside WhatsApp, nobody at MavensFLY ever sees the enquiry or the number.
- **6. Why it is a problem:** These are people who typed their number and asked for a price. The code to keep them for staff was written but is not switched on for these pages, so warm leads are dropped for no reason.
- **7. Recommended solution:** Add to these four pages the same seven script lines the home page has (mf-staging-config.js through mf-enquiry.js). Nothing changes on screen. In the same change, make the saver ignore a submit that the form itself rejected (today it would reuse the earlier result text and save the bad number). Tell staff first, because hotel, flight, group and transport enquiries will start appearing in the console. Test on staging before going live.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Every hotel, flight, group-ticket and transport enquiry is kept with the customer's number, even if they never press Send in WhatsApp.
- **10. Expected technical or SEO benefit:** The generate_lead event also starts firing for these four forms, so they can be counted.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 4 confirmed; 1 confirmed, relabelled; 1 confirmed with corrections; 1 not yet re-checked (of 7 specialist findings merged here)
- **Chief Auditor's ruling:** Seven reports of one cause: the enquiry-saving scripts are loaded on 26 pages and on none of the pages that hold these forms; the contact form has no save at all although the page promises 'every enquiry gets a reference'. One specialist rated it Medium; ruled High because a WhatsApp number is collected and then thrown away. Owner decision first, because saved enquiries enter the staff pipeline. The Enquire panel is M-004 and lead source is M-092.
- **Merged from:** A15-03 (Conversion Rate Optimization): Hotel, flight, group-ticket and transport forms ask for a WhatsApp number but never save the enquiry; A01-02 (Business Strategy & Model): Most enquiry routes leave no record: only the trip planner, 3 booking pages and 19 unlinked visa pages save anything; A05-05 (Technical Architecture & System): Lead-saving scripts load on only 26 of 168 pages: four enquiry forms never reach the CRM and the ad source is lost; A18-04 (Analytics, Tracking & MarTech): Hotel, flight, group-ticket, transport and contact forms never reach the staff console or analytics; A06-11 (Pre-rendering, SSR & Frontend Performance): Lead-capture scripts are on the wrong pages: the four service enquiry forms never load the code that saves an enquiry; A15-14 (Conversion Rate Optimization): Contact page promises 'every enquiry gets a reference', but its form sends no reference, saves nothing and confirms nothing; A03-18 (UI/UX): Contact page promises 'every enquiry gets a reference' but the form creates none; no map link, opening hours or email anywhere

### M-004 — The Enquire panel on every page asks for no contact detail and saves nothing; four taps are needed before staff hear anything

- **1. Issue:** The Enquire panel on every page asks for no contact detail and saves nothing; four taps are needed before staff hear anything
- **2. Affected page or component:** Enquire sheet (#sheetForm), opened by the round Enquire button on every page at phone width; the home page form (#enquiryForm)
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15); UI/UX (Agent 03)
- **4. Actual evidence:** Playwright on the local copy at 390x844 and 360x640 (agents/15/t01_home.cjs, t02_sheet.cjs). The sheet has three dropdowns (service, duration, city) and no name or phone field. On /visas/uae, /hotels and /umrah-packages/lahore it opened pre-set to 'Umrah package · 15 days · Lahore' every time. Tapping 'Check options' shows no options; it shows 'Your enquiry is ready' and a second button, 'Continue on WhatsApp'. On a 360x640 screen that second button was at y=739, below the visible screen, inside the sheet. Choosing 'Air ticket' produced the message 'I need: Air ticket. Duration: 15 days. Departing from: Lahore.'. Console on submit: 'payload built, write gated off — form has no phone field (owner decision pending)'. 0 network requests; nothing saved.
  - `site:assets/js/mf-config.js:97` — "MF.config.enquiryWriteEnabled = false;"
  - `site:assets/js/mf-enquiry.js:23` — "city ONLY — no name, no phone, no email. A live inquiry without"
- **5. Current condition:** From the bottom bar a visitor needs four actions before staff hear anything: Enquire, Check options, Continue on WhatsApp, then Send inside WhatsApp. The message is the same on every page and does not say which page, package or visa the visitor was reading. If the visitor stops before Send, nothing is kept.
- **6. Why it is a problem:** This is the one enquiry button that is always on screen on a phone. Each extra tap is a chance to stop, the button label promises options that never appear, and staff must ask again what the visitor wanted. People who stop one tap short disappear without a trace.
- **7. Recommended solution:** Owner decision (the code notes it as pending): add one WhatsApp-number field and switch saving on, so the enquiry is kept even if WhatsApp is never opened. Also: pre-select the service from the page the visitor is on and add the page name to the message; show Duration only for Umrah; rename the button to say what it does ('Send on WhatsApp'); open WhatsApp on that same tap.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Enquiries from the most-used button are kept with a number and the page they came from, and reach WhatsApp in fewer taps.
- **10. Expected technical or SEO benefit:** The saving code already written for these forms can be switched on; generate_lead fires for the main enquiry path.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** The verified defect and the proposed remedy (add one WhatsApp-number field and switch the existing save on) are the same piece of work. Accepted with the condition one specialist set: measure whether the extra field reduces completed enquiries before keeping it.
- **Merged from:** A15-05 (Conversion Rate Optimization): The Enquire button on every phone page builds a generic Umrah message, asks for no contact detail and saves nothing; A03-29 (UI/UX): Opportunity: save each enquiry before WhatsApp opens by adding one field (WhatsApp number) to the enquiry panel

### M-005 — 'Book', 'Enquire' and 'Request a quote' all open the booking form, which wants a bank receipt or cash before any price is confirmed

- **1. Issue:** 'Book', 'Enquire' and 'Request a quote' all open the booking form, which wants a bank receipt or cash before any price is confirmed
- **2. Affected page or component:** /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7; the 'Request a quote' and 'Enquire' buttons on the three /package/umrah-* pages
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15); Business Strategy & Model (Agent 01); UI/UX (Agent 03)
- **4. Actual evidence:** Playwright on the local copy (agents/15/t03_book.cjs). Step 3 offers two choices only: 'Bank transfer' (pre-selected) and 'Cash at our Lahore office'. With bank transfer, Submit without a file shows 'Please attach your bank transfer receipt.' and the form does not go on. The summary shows 'Total payable PKR 570,000' (two travellers by default) beside 'Final quote confirmed by our team'. The visa form has a third choice, 'Decide with our team (recommended)', that the booking form lacks. On the package page three different labels lead to this one form: 'Book this package', 'Request a quote' and the sticky 'Enquire'.
  - `site:book/umrah-economy-15/index.html:151` — "Tell us who is travelling. Prices are confirmed in writing before you pay anything."
  - `site:book/umrah-economy-15/index.html:199` — "<label for="bkReceipt">Attach payment receipt *</label>"
- **5. Current condition:** A visitor taps 'Enquire' or 'Request a quote — free, no obligation' and lands on a three-step form. It asks for passport, CNIC and photo, then for proof of a bank transfer of the full 'from' price, before any person has confirmed dates, hotels or the real price. The only way to submit without paying is to choose cash at the Lahore office.
- **6. Why it is a problem:** Asking for full payment before a confirmed quote contradicts the site's own promise and is a very large ask from a first-time visitor, above all one outside Lahore. A visitor who only wanted a quote has no way to finish this form.
- **7. Recommended solution:** Add a third payment choice, as the visa form has: 'Confirm the price first (recommended)' — submit now, staff confirm the price on WhatsApp, pay afterwards — and make it the default. Make each button label match where it goes: keep 'Book this package' for the form and send 'Request a quote' to WhatsApp or the trip planner. This is a business choice for the owner.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Visitors can reserve a package with their documents and number without sending money to a company they have not yet spoken to.
- **10. Expected technical or SEO benefit:** Booking and visa flows behave the same way; the 'decide with team' value already exists in the saved record format.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections; 1 confirmed (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Three specialists, one cause, one remedy: add a third payment choice, 'confirm the price with me first', as the visa form already has. This changes how bookings are taken, so it is the owner's decision; no price is changed. Title corrected after the skeptics' re-checks: the form can be finished without a receipt by choosing cash at the Lahore office, and documents can be sent on WhatsApp instead; the defect is the gap between the button's words, the default path and the promise 'before you pay anything'.
- **Merged from:** A15-07 (Conversion Rate Optimization): Package booking will not submit without a bank receipt or a cash-at-Lahore choice, though it promises 'before you pay anything'; A01-05 (Business Strategy & Model): 'Book this package' demands a payment receipt before any price is confirmed, and saves nothing until the last step; A03-07 (UI/UX): 'Enquire', 'Request a quote — free, no obligation' and 'Book' all open the full booking form; by default it asks for ID documents and a bank receipt

### M-006 — Document and receipt uploads refuse any file over 600 KB, which rules out most phone-camera photos; the receipt has no other route

- **1. Issue:** Document and receipt uploads refuse any file over 600 KB, which rules out most phone-camera photos; the receipt has no other route
- **2. Affected page or component:** Steps 2 and 3 of /book/* (three documents and the receipt), all 19 /apply-visa/* pages (3 to 7 documents and the receipt), the form on /visas/saudi-arabia-umrah
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15); UI/UX (Agent 03)
- **4. Actual evidence:** Playwright on the local copy (agents/15/t03_book.cjs): choosing a 2.5 MB JPEG in the passport field showed 'File too large (max 600 KB). A phone photo or screenshot works best.' and the file was dropped; the same happened in the receipt field, which is required for bank transfer. A 590 KB file was accepted. The limit is fixed in code and no step shrinks the picture. I did not measure customers' phones; a photo straight from a current phone camera is normally several megabytes.
  - `site:assets/js/mf-config.js:48` — "MF.MAX_FILE_BYTES = 600 * 1024;"
  - `site:book/umrah-economy-15/index.html:172` — "File too large (max 600 KB). A phone photo or screenshot works best."
- **5. Current condition:** The visitor photographs a passport or a bank receipt and picks the photo. The site refuses it and tells them to use a phone photo, which is what they just did. For documents there is a 'send on WhatsApp instead' way out. For the bank receipt there is none, so the booking cannot be submitted.
- **6. Why it is a problem:** This stops people at the last step, after they have already paid. The site offers no way to shrink the photo and no other route for the receipt.
- **7. Recommended solution:** Shrink photos in the browser before upload (resize to about 1600 px wide and save as JPEG, which lands well under 600 KB), so any camera photo works. Keep the 600 KB storage limit. The resize changes nothing on screen. Separately, offer 'I will send the receipt on WhatsApp' for the receipt, as already exists for documents; that part is visible and needs the owner's approval.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Customers can finish a paid booking with an ordinary photo of their passport and receipt.
- **10. Expected technical or SEO benefit:** Smaller, uniform uploads: faster saves on mobile data and no rejected files.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed, relabelled (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: both tested the same 600 KB limit. Accepted fix is to shrink photos in the browser before upload, which changes nothing on screen; offering 'send the receipt on WhatsApp' is a visible addition and needs separate approval. How the files are stored is M-107. Approval changed on the skeptic's ruling: shrinking the photo in the browser is invisible and can be prepared first, but the new message and a WhatsApp route for the receipt are wording a visitor sees. Raising the limit is not the fix: the files are stored inside database records (M-107).
- **Merged from:** A15-08 (Conversion Rate Optimization): Uploads over 600 KB are refused with the advice 'a phone photo works best'; the bank receipt upload has no alternative; A03-08 (UI/UX): Document and receipt uploads refuse normal phone photos: anything over 600 KB is rejected, with a message saying a phone photo works best

### M-010 — After 'Check options', 'Continue on WhatsApp' can land below the screen on short phones and on desktop, so the tap seems to do nothing

- **1. Issue:** After 'Check options', 'Continue on WhatsApp' can land below the screen on short phones and on desktop, so the tap seems to do nothing
- **2. Affected page or component:** The Enquire panel (round button in the bottom bar) on all 168 pages, at visible heights of 720 px or less
- **3. Responsible specialist:** Mobile & Responsive (Agent 16); UI/UX (Agent 03)
- **4. Actual evidence:** Local test, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/sheet2.cjs (results in sheet2.json) and interact.cjs (interact.json): I opened the panel and pressed 'Check options →' at nine screen heights. The 'Continue on WhatsApp →' button is drawn at y = 714-772 when the visible height is 640, 672, 700 or 720 px: 0 px of it is on screen. At 760 px only 31 of its 48 px show; it is fully visible only from about 780 px. The panel does not scroll to the result (panel scroll position stays 0) and focus does not move. At 320x568 nothing visible changes at all after the tap: no part of the result shows, the WhatsApp button is 187 px below the bottom of the screen, and even the panel's own 'Close' button is off-screen (y = 569-613). A phone sold as 360x800 never gives the browser all 800 px: the address bar and system bars take part of it (their exact height on customers' phones was not measured here). StatCounter, read 2 Dec 2026 (https://gs.statcounter.com/screen-resolution-stats/mobile/pakistan), lists 360x800 as the most common phone screen in Pakistan in November 2026 (19.84%), followed by 360x820 and 360x806. Screenshots: /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/enquiry-sheet-result-360x700.png, enquiry-sheet-result-360x640.png, enquiry-sheet-result-320x568.png.
  - `site:assets/js/main.js:63` — "$(resultId).classList.add('show');"
  - `site:assets/css/site.css:196` — "max-height:88vh;overflow-y:auto}"
- **5. Current condition:** The visitor taps Enquire, picks three options and taps 'Check options'. A box saying 'Your enquiry is ready… Tap below' appears at the bottom edge, but the button it refers to is under the edge of the screen. The visitor has to discover that the panel itself scrolls. On a small phone nothing appears to change.
- **6. Why it is a problem:** This is the main enquiry button on every phone page, and the last tap before WhatsApp is the one that is hidden. Colleagues found the same fault in the home page's own form (A03-10) and that the panel saves nothing (A15-05); this adds that the panel fails in the same way, on every page, at the screen heights most Pakistani phones have.
- **7. Recommended solution:** Smallest fix, no visible redesign: after 'Check options' is pressed, scroll the result into view inside the panel and move focus to the WhatsApp button (two lines in main.js). Better, and in line with A03-10 and A15-05: make it one step — the button reads 'Send on WhatsApp →' and opens WhatsApp directly. Also keep the Close control pinned at the top of the panel so it is reachable on a 320 px phone.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Visitors who start an enquiry from any page actually reach WhatsApp instead of stopping at a box with no visible button.
- **10. Expected technical or SEO benefit:** One behaviour fix in a shared script repairs all 168 pages.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed, relabelled; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Same two-step form, measured on the home page by one specialist and in the Enquire panel by another. The smallest fix (scroll the result into view) needs no approval; turning it into one step, 'Send on WhatsApp', is the better change but is visible and belongs with M-004. Title narrowed after the skeptic's re-check: on tall phones the result is hidden only when the button rests just above the bottom bar; on a 375 by 667 phone and on desktop it is cut off as loaded.
- **Merged from:** A16-01 (Mobile & Responsive): On phones whose browser shows 720 px or less of height, the 'Continue on WhatsApp' button in the Enquire panel opens below the screen; on a 320x568 phone nothing seems to happen; A03-10 (UI/UX): Home page enquiry form: after 'Check options' the result can land below the visible screen (short phones, desktop, button near the bottom bar)

### M-011 — Builder's notes are shown to customers: 'Live URL' on 166 pages, '(live SEO copy)' on 14 visa pages, 'nothing is saved' on the planner

- **1. Issue:** Builder's notes are shown to customers: 'Live URL' on 166 pages, '(live SEO copy)' on 14 visa pages, 'nothing is saved' on the planner
- **2. Affected page or component:** Breadcrumb of 166 pages; /plan result screen; the booking PDF from /book/*; the four /info/* policy pages and /guides; 14 /visas/<country> pages; /account
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15); Business Strategy & Model (Agent 01); UI/UX (Agent 03); On-page SEO & Keyword Strategy (Agent 08); Technical Architecture & System (Agent 05); Analytics, Tracking & MarTech (Agent 18); Technical SEO (Agent 07)
- **4. Actual evidence:** evidence/main_text.json: the words 'Live URL:' are in the visible text of 166 pages; the screenshot package__umrah-economy-15--mobile-fold.jpg shows it under the header. Playwright on the local copy: the PDF downloaded from the booking confirmation contains the line 'Preview copy - not a live booking.' (agents/15/dl/MF-REQ-261202-6459.pdf, from t03_book.cjs). The /plan result screen shows the 'Preview:' note even when the plan was saved (agents/15/shots/t07_stub_ok_final_panel.png). /account answers a sign-in attempt with 'Preview: sign-in is not connected in this preview.' (agents/15/t14_account.cjs). 14 visa country pages show the words '(live SEO copy)' (grep).
  - `site:package/umrah-economy-15/index.html:135` — "<span class="live-url" id="dUrl">Live URL: /package/umrah-economy-15</span>"
  - `site:assets/js/main.js:327` — "'Preview copy - not a live booking.'"
- **5. Current condition:** Text written for the people who built the site is on the live pages. A customer who has just booked and paid can download a PDF that says it is not a live booking. The refund and payment policy pages tell the reader that the wording is a placeholder.
- **6. Why it is a problem:** These lines make a real company look like a test site at exactly the points where trust is needed: the booking confirmation, the payment step and the refund terms.
- **7. Recommended solution:** Remove 'Live URL' from the breadcrumb on every page. Remove the 'Preview' note on /plan and the last line of the booking PDF. Delete the words '(live SEO copy)'. Replace the 'Please read … placeholder wording' note on the four policy pages once the owner has confirmed the wording. Either connect the /account sign-in or remove that page.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** The site reads as a finished, trustworthy business at the moments customers decide and pay.
- **10. Expected technical or SEO benefit:** Removes leftover scaffolding text from 166 pages and from the booking PDF.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Fixed; live since 3 December 2026 (release 1, approval pack A3/A4)
- **Independent re-check:** 4 confirmed; 3 confirmed with corrections (of 7 specialist findings merged here)
- **Chief Auditor's ruling:** Seven reports of leftover preview text; the plain-text breadcrumb is included because it is the same line and the same fix. Not covered by this fix and tracked separately: the 'placeholder wording' notice on the policy pages (M-012), the dead sign-in page (M-053) and the two fee figures on 14 visa pages (M-048).
- **Merged from:** A15-09 (Conversion Rate Optimization): Build notes are shown to customers: 'Live URL' on 166 pages, 'nothing is saved in this preview', a PDF saying 'not a live booking'; A01-09 (Business Strategy & Model): Builder's notes are shown to customers as they convert: 'nothing is saved in this preview', 'not a live booking'; A03-03 (UI/UX): Internal developer notes are shown to customers: 'Live URL' on 166 pages, 'placeholder wording' on the policy pages, 'Preview' messages; A08-11 (On-page SEO & Keyword Strategy): Builder's notes are shown to customers: "Live URL" on 166 pages, "(live SEO copy)" on 14 visa pages, "placeholder wording" on 4 policy pages; A05-15 (Technical Architecture & System): Preview leftovers are live: a false 'nothing is saved' note, a 'Preview copy' booking PDF, a dead sign-in page and debug labels; A18-12 (Analytics, Tracking & MarTech): Trip planner tells visitors 'nothing is saved in this preview', but on the live site the plan, name and WhatsApp number are saved; A07-17 (Technical SEO): The breadcrumb trail on 166 pages is plain text with no links, and each prints a leftover 'Live URL:' label next to it

### M-012 — All four policy pages (refund, terms, privacy, payment) say their wording is a placeholder, and the refund policy gives no amounts

- **1. Issue:** All four policy pages (refund, terms, privacy, payment) say their wording is a placeholder, and the refund policy gives no amounts
- **2. Affected page or component:** /info/payment-methods, /info/privacy-policy, /info/refund-policy, /info/terms-and-conditions; the payment steps on /book/*, /apply-visa/* and /visas/saudi-arabia-umrah
- **3. Responsible specialist:** Business Strategy & Model (Agent 01); Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Line 137 of each of the four files carries the same notice. It is visible: in my local run on 2 Dec 2026 the box measured 342 x 164 px on a phone screen, and it appears at the top of evidence screenshot info__refund-policy--mobile-s01.jpg. A search of every page shows the four policies are linked only from each other; the footer has no policy links, and /faqs says 'see our refund policy page' without a link. The refund policy says nothing about instalment plans, and the owner's own compliance checklist marks the complaints route as 'not stated'.
  - `site:info/refund-policy/index.html:137` — "The source file marks it as placeholder wording for the owner to review with counsel and refine via the admin panel"
  - `site:info/refund-policy/index.html:138` — "Cancellations within 15 days of departure are not eligible for a refund"
- **5. Current condition:** The refund policy, terms, privacy policy and payment page each open with a box saying the text is placeholder wording awaiting the owner's review. None of them can be reached from the menu, the footer or the screens where customers pay.
- **6. Why it is a problem:** The business takes 40% advances and visa fees. In any dispute the customer can show the company's own page calling its refund policy a placeholder. Customers who want to read the rules before paying cannot find them, which the owner's compliance notes list as a requirement.
- **7. Recommended solution:** Owner, with a lawyer, signs off final wording that also covers instalments, visa refusals and how to complain. Remove the notice. Add the four links to the footer and beside every 'Submit' button where money is involved.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Clear rules the business can rely on in a dispute, and visible rules that make a nervous first-time pilgrim more willing to pay.
- **10. Expected technical or SEO benefit:** Policies become reachable pages; the compliance checklist item on 'terms shown before payment' is met again.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Split from the builder's notes (M-011) because the fix is different: the owner, with legal advice if he wishes, must approve real wording before the notice can go. Linking the policies from the footer and the payment step is part of M-017; the wording should be approved first. The content specialist adds what the placeholder hides: no service charge or deposit is stated as a number, the FAQ points to refund terms 'per fare and season' that do not exist, and the instalment offer (M-035) has no cancellation terms. It is the same job, real policy wording from the owner, so it is merged. The proposed refund table needs figures only the owner can set; none may be drafted as if decided.
- **Merged from:** A01-08 (Business Strategy & Model): All four policy pages tell customers their wording is a placeholder, and no page a buyer visits links to them; A14-02 (Content Strategy & Copywriting): Refund policy has a 15-day rule but no service-charge or deposit amount; FAQ promises terms that do not exist; instalment offer has none

### M-013 — 'Government Registered' is on all 168 pages with no number or register named; 'since 2014', '10K+ travellers' and '24/7' are also unproven

- **1. Issue:** 'Government Registered' is on all 168 pages with no number or register named; 'since 2014', '10K+ travellers' and '24/7' are also unproven
- **2. Affected page or component:** All 168 pages (top bar and footer), 15 hero pills, /, /about, /contact status rows, 22 payment steps, 12 city pages, og-image.png
- **3. Responsible specialist:** Branding & Corporate Identity (Agent 02); Business Strategy & Model (Agent 01); Competitor & Market Intelligence (Agent 19); Conversion Rate Optimization (Agent 15); Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Counts over the site's HTML, re-run 3 Dec 2026: 'Government Registered' appears 360 times in the visible text of 168 pages: top bar 168 pages, footer sentence 168 pages, hero pill 15 pages, 'Status: Government Registered — MavensFly Travel And Tours Pvt Ltd.' on /, /about and /contact, a home page tile. Related wording: the badge 'Pvt Ltd company' on 22 payment steps (3 booking pages and 19 visa application pages), beside 'Secure checkout' on the same 22 and 'Bank-verified payments' on the 3 booking pages; 'Is MavensFly a registered travel agency in <City>?' 24 times on 12 city pages; 'As a registered travel company we file your Nusuk application' on 5 pages. The phrase is also drawn into og-image.png. The site names no registering body, gives no number, shows no certificate and links to no register (0 matches for SECP, DTS, IATA or CUIN). The legal name beside the claim is 'MavensFly Travel And Tours Pvt Ltd' (206 times on 167 pages); the two company bank accounts on the payment step are titled 'MAVENS FLY TRAVEL AND TOURS (SMC-PRIVATE)' and 'MAVENS FLY TRAVEL AND TOURS SMC PVT LTD' (main.js lines 299-300). The project's own rule (app_constants.dart lines 7-13) allows the status only until the owner supplies a number. Whether the claim is true was not judged. One public list of renewed Punjab tourist-service licences (dts.punjab.gov.pk, saved 2 Dec 2026) has no row with 'Maven' in the name; that is one list of one kind of licence and proves nothing about company registration.
  - `site:index.html:97` — "<span class="reg">Government Registered</span>"
  - `site:index.html:385` — "<b>Status</b><span>Government Registered — MavensFly Travel And Tours Pvt Ltd.</span>"
- **5. Current condition:** A sceptical customer can verify nothing from the site. He can check: the phone number (by calling), the office (by visiting) and that the bank account title contains the words 'Mavens Fly Travel and Tours'. He cannot check: which government body, any registration or licence number, the exact registered name, or who is behind the two personal accounts (A01-15).
- **6. Why it is a problem:** A trust line repeated on every page with nothing behind it reads as decoration, and in the Umrah trade customers are told by the authorities to ask for a licence number. The mismatch between 'Pvt Ltd' and 'SMC-PRIVATE' is small, but it sits on the one screen where the customer is deciding whether to transfer money.
- **7. Recommended solution:** The owner supplies the facts, then the trust line is rewritten once and reused everywhere. Recommended form: 'Registered with <body> — No. <number>' linked to a 'Company details' block on /about that shows the exact registered name (as on the certificate, including 'SMC' if that is the legal form), the registration number, the tourist-services licence number if one is held, the office address and a photo of the certificate. Use the exact registered name in the 'Status' row and on the payment step so it matches the bank account titles letter for letter. Reduce the repeats: one line in the footer, one on /about and /contact, one beside the bank details. Until a number can be shown, keep the two words only. Drop 'Secure checkout' (22 pages: the 3 booking pages and the 19 visa application pages) and 'Bank-verified payments' (the 3 booking pages), which describe nothing a customer can test; no payment is taken on the site. Related: A01-11, A04-18, A13-07, A15-20, A19-06.
- **8. Priority:** High — Needs information from the owner
- **9. Expected business benefit:** The trust line becomes proof a customer can check in one minute, at the moment he is asked to pay.
- **10. Expected technical or SEO benefit:** One legal name for structured data ('legalName'), the footer and the payment step.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 4 confirmed; 1 confirmed with corrections; 1 added by the skeptic (of 6 specialist findings merged here)
- **Chief Auditor's ruling:** Five reports of one gap: claims with nothing a customer can check. Classed as needing the owner's information, not as a proven fault: the claims may be true, and nothing may be invented. The proposed 'proof strip' design is accepted only for items the owner can evidence; if no registration fits the words, the words change. Added on re-check (A02-91): 20 pages also say MavensFLY itself files Umrah e-visas on Nusuk; no page names a licence or the partner it files through. It is the same question to the owner, so it is settled with the same facts and one approved sentence.
- **Merged from:** A02-02 (Branding & Corporate Identity): 'Government Registered' appears 360 times and names no register; the legal name beside it differs from the bank account titles; A01-11 (Business Strategy & Model): Trust claims stand without proof beside them: 'since 2014', '10K+ travellers', '24/7', 'Government Registered' — and zero reviews; A19-06 (Competitor & Market Intelligence): 'Government Registered' appears on 168 pages with no number; showing one would put MavensFLY ahead of 8 of 10 rivals; A15-20 (Conversion Rate Optimization): At the moment of paying, the site shows no registration number, no customer reviews and no opening hours, only unproven badges; A04-18 (Creative Director & Visual Design): Trust is typed, not shown: 'Government Registered' is an 11-pixel line and the proof row has no number, face, document or rating; A02-91 (Branding & Corporate Identity): 20 pages say MavensFLY itself files Umrah visas on Nusuk ('Pakistani operator…'); no page names a licence or the partner it files through

### M-014 — The site shows no customer review while all 10 rival sites compared show reviews or a rating; new reviews go to a private WhatsApp chat

- **1. Issue:** The site shows no customer review while all 10 rival sites compared show reviews or a rating; new reviews go to a private WhatsApp chat
- **2. Affected page or component:** /reviews, /about, the whole site
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13); Competitor & Market Intelligence (Agent 19); Google Search & Indexing (Agent 12)
- **4. Actual evidence:** reviews/index.html line 137: 'No reviews published yet.' Both 'Share Your Review' buttons (lines 140 and 149) open a WhatsApp chat with a pre-filled message; nothing on the site points to a Google review page. evidence/inventory.json: /reviews has 0 inbound links, so it is reachable only from sitemap.xml (evidence/INVENTORY.md line 394 lists it as an orphan). /about shows '10K+ Happy Travelers' (line 150). grep: no star ratings and no review markup anywhere, which is correct. The owner's to-do file says the Google profile already holds reviews: 'You have 4 — aim for 20+' (docs/OWNER-TODO.md line 144) — a note in the repository that I could not verify. Web search on 2 Dec 2026 found no reviews of the business on Google, Trustpilot or Tripadvisor.
  - `site:reviews/index.html:137` — "<h3>No reviews published yet.</h3>"
  - `site:reviews/index.html:140` — "want%20to%20share%20my%20review%3A%20" target="_blank" rel="noopener">Share Your Review →</a>"
- **5. Current condition:** A visitor who looks for reviews finds an empty page, if they find it at all. A customer who wants to leave one is sent to WhatsApp, where nobody else will ever read it. If real Google reviews exist, the website hides them.
- **6. Why it is a problem:** Reviews are the first thing a stranger checks before sending a passport and a bank transfer, and one of the main things Google uses to decide which local business to show. A WhatsApp review helps with neither. And '10K+ happy travellers' beside 'no reviews yet' reads worse than saying nothing.
- **7. Recommended solution:** An honest review routine, no shortcuts. (1) The owner copies the review link from the Google profile ('Ask for reviews'). (2) Every customer gets the same short WhatsApp message with that link two or three days after they return or their visa arrives — every customer, not only the happy ones; Google forbids picking. (3) No discount, gift or refund in return for a review; no reviews from staff or family; never write one for a customer. (4) Reply to every review within two days, politely and without private details. (5) On /reviews replace the WhatsApp button with 'Review us on Google' and add 'Read our reviews on Google'; show a customer's words on the page only with their written permission, first name and city, unedited. (6) Link /reviews from the footer and the home page. (7) Keep star ratings out of the site's structured data. (8) Remove or prove '10K+ Happy Travelers'.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Real, public proof from real customers — the cheapest trust the business can earn — and better visibility on Google Maps.
- **10. Expected technical or SEO benefit:** A steady flow of Google reviews is a direct local ranking signal; /reviews stops being an orphan page.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections; 1 confirmed; 1 added by the skeptic (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: the defect on the site and the market comparison. Accepted only as an honest routine: real reviews collected on the Google profile and quoted word for word; no written, paraphrased, selected or rewarded reviews. Depends on M-021. Two additions. The local-search skeptic found that the staff console still collects and approves reviews which the fixed-text Reviews page can never show: the owner should count what is stored there, as a second honest source, and that console tab needs the same 'does not change the website' label as M-033. The indexing specialist's rule is adopted: no star-rating data for the agency's own reviews, which Google does not display and may penalise.
- **Merged from:** A13-09 (Local SEO & Google Business): Reviews: the site says 'No reviews published yet', sends new reviews to a private WhatsApp chat, and nothing links to /reviews; A19-02 (Competitor & Market Intelligence): All 10 rival sites display customer reviews or a rating; MavensFLY displays none while claiming '10K+ Happy Travelers'; A13-91 (Local SEO & Google Business): The staff console still collects and approves customer reviews, but the public Reviews page is fixed text and can never show one; A12-07 (Google Search & Indexing): When reviews go on the site, do not mark the agency's own score for Google stars: Google excludes it, and an untrue rating risks a penalty

### M-015 — 37 page titles, 20 on-page headings and 5 questions still say '2026'; only 2 titles say '2027' and '© 2026' is typed into 168 footers

- **1. Issue:** 37 page titles, 20 on-page headings and 5 questions still say '2026'; only 2 titles say '2027' and '© 2026' is typed into 168 footers
- **2. Affected page or component:** /umrah-packages, /package/umrah-executive-10, /package/umrah-vip-7, /tours, /umrah-cost-from-pakistan, the 12 /umrah-packages/<city> pages and the 20 /visas/<country> pages (titles); 13 of their descriptions; "prices 2026" sub-headings on 20 pages; home and /services question "…in 2026?"
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08); Business Strategy & Model (Agent 01); Competitor & Market Intelligence (Agent 19); Branding & Corporate Identity (Agent 02); Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Counted from evidence/inventory.json on 2 Dec 2026: 37 indexable pages have "2026" in the title, 13 in the description, 20 in a sub-heading; only /ramadan-umrah-packages-2027 and /services/ramadan-umrah-2027 have "2027" in the title. The Umrah season people are booking now runs into 2027 (the site's own Ramadan page gives 8 Feb–9 Mar 2027). Search observation, 2 Dec 2026, made with a US-based web search tool — not Google Pakistan and not a rank tracker. For "Umrah packages from Lahore" and "Umrah package price in Pakistan 2027" the results I saw carried both years, e.g. https://www.trips.pk/umrah/umrah-packages-lahore/ (title read as "Umrah Packages from Lahore 2026–27 | Prices & Hotels") and https://www.trips.pk/umrah/umrah-packages/ ("COMPLETE 2026/2027 GUIDE"). Related findings by colleagues: A01-13 reports the same 37 titles. What this report adds: the replacement title for every page (keyword map) and what competing results show.
  - `site:umrah-packages/index.html:20` — "<title>Umrah Packages 2026 Pakistan — from PKR 285,000 | MavensFly</title>"
  - `site:umrah-packages/lahore/index.html:20` — "<title>Umrah Packages from Lahore 2026 | MavensFly Travel</title>"
- **5. Current condition:** Someone searching in December 2026 for a January–March 2027 Umrah, or a 2027 visa fee, sees MavensFLY results labelled 2026 next to competitors labelled 2026–27 or 2027.
- **6. Why it is a problem:** From 1 January 2027 a title that says 2026 will read as last year's price. People booking a January-March 2027 Umrah are searching now, and the competing pages seen already say 2026-27. Whether this costs clicks today has not been measured (no Search Console access).
- **7. Recommended solution:** 1) Owner confirms which prices hold for 2027. 2) Change the year to 2027 in the 37 titles, 13 descriptions, the "prices 2026" sub-headings and the two "…in 2026?" questions (the keyword map in the report gives the new title for every page), and update each page's date in sitemap.xml. 3) Add a visible line "Prices last checked: <month year>" to price pages. 4) Put a "year roll-over" task in the calendar for every 1 November so this does not recur — or drop the year from the 20 visa titles if nobody will maintain them.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Listings look current at the moment customers are choosing an agent for the 2027 season, including Ramadan.
- **10. Expected technical or SEO benefit:** Titles match year-qualified queries ("Umrah packages 2027", "Dubai visa price 2027"); fresh sitemap dates prompt re-crawling.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 4 confirmed, relabelled; 1 confirmed (of 5 specialist findings merged here)
- **Chief Auditor's ruling:** Three specialists counted the same 37 titles; the hand-typed footer year is added because it is the same year roll-over pass. Ratings were High, Medium, Medium and Low: ruled High because the date is 2 December and nearly every trip sold from now travels in 2027. The owner confirms which prices hold for 2027 before a year is printed beside them. The content specialist adds the visible headings and questions (22 pages) and the Ramadan page's advice to book in 'October to December 2026'. Its remedy is adopted: take the year out of headings unless the year is the subject, and show freshness as a 'prices checked on' date instead (M-161). A skeptic relabelled one member (A01-13) a recommendation; the titles themselves are verified.
- **Merged from:** A08-03 (On-page SEO & Keyword Strategy): 37 page titles still say "2026" in December 2026; only 2 say "2027", while pages seen in search results already say 2026–27; A01-13 (Business Strategy & Model): 37 page titles say 2026 and the Ramadan page says to book in 'October to December 2026' — both are out of date within weeks; A19-08 (Competitor & Market Intelligence): Rival titles already say '2026-27' or '2027' while 37 MavensFLY titles say '2026' only; A02-09 (Branding & Corporate Identity): '© 2026' is typed by hand into the footer of 168 pages and will be out of date on 1 January 2027; A14-11 (Content Strategy & Copywriting): '2026' is written into 20 on-page headings and 5 questions, and the Ramadan page still advises booking in 'October to December 2026'

### M-016 — Customer quotations and vouchers carry two phone numbers, a Gmail address and 'JazzCash / EasyPaisa' that appear nowhere on the website

- **1. Issue:** Customer quotations and vouchers carry two phone numbers, a Gmail address and 'JazzCash / EasyPaisa' that appear nowhere on the website
- **2. Affected page or component:** Staff console: quotation and voucher PDFs (lib/features/admin/quotation/document/), compared with invoice PDFs (lib/core/utils/export/pdf_branding.dart) and the public website
- **3. Responsible specialist:** Branding & Corporate Identity (Agent 02)
- **4. Actual evidence:** Read in the console code on 2 Dec 2026; I did not generate a PDF. The quotation module has one built-in company profile (document_models.dart lines 89-101) and uses it unchanged in three places ('const DocumentCompany()' in admin_quotation_builder.dart lines 822 and 869 and quotation_adapter.dart line 1113). That profile holds: name 'MavensFLY Travel & Tours'; a service line 'Umrah • Visas • Air Ticketing • Hotels'; address 'Lahore, Pakistan' with no street; two mobile numbers (lines 93-94), neither of which is the website's +92 325 7359610; a Gmail address; and a payment note 'bank transfer / JazzCash / EasyPaisa (account details shared on request)'. The PDF templates print all of these (quotation_pdf_simple.dart line 197 and lines 491-503, quotation_pdf_premium.dart lines 747-800, document_pdf_theme.dart lines 299-304). The other document family in the same console (invoices, statements, vouchers built with pdf_branding.dart lines 246-258) prints 'MavensFly Travel & Tours (Pvt) Ltd', the full office address, the address ticketing@mavensflytravel.com and wa.me/923257359610. The website prints only +92 325 7359610 (1,098 WhatsApp links and 388 call links, all the one number), shows no email address, has 0 mentions of JazzCash or EasyPaisa (grep over all HTML and JS), and tells customers: 'MavensFLY receives payments only in the accounts listed on this page. We never change bank details over a call or message.'
  - `console:lib/features/admin/quotation/document/document_models.dart:90` — "this.name = 'MavensFLY Travel & Tours',"
  - `console:lib/features/admin/quotation/document/document_models.dart:92` — "this.address = 'Lahore, Pakistan',"
- **5. Current condition:** A customer who enquires on the website and then receives a quotation sees a company with a different address line, two phone numbers that appear nowhere on the website, a free Gmail address, and an offer to pay by JazzCash or EasyPaisa to an account 'shared on request'. An invoice from the same office shows a third set of details. The website tells the same customer that payment details never change by message.
- **6. Why it is a problem:** This is exactly the pattern the website's own safety note teaches customers to distrust: different numbers and a payment account sent privately. A careful customer may stop; a careless one is being trained to accept payment details that are not on the website, which is how impostors take money in a company's name. It also means the company presents three different sets of contact details depending on which document is opened.
- **7. Recommended solution:** The owner confirms one set of company details: the public name, the full office address, the phone and WhatsApp numbers customers may be given (and who answers each), one email address on the company domain, and the accepted ways to pay. Put that single set in one place in the console and make both PDF families read it. If JazzCash or EasyPaisa are really accepted, say so on the website's payment page with the account title; if not, remove the words from the quotation. If the two extra numbers are real desk lines, list them on the Contact page so a customer can check them.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Every paper a customer receives matches the website, so nothing looks like a scam at the moment money is requested.
- **10. Expected technical or SEO benefit:** One company profile in code instead of two built-in copies that drift apart.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Read in the staff console's code; no PDF was generated for this audit. The owner confirms one set of company details and both document families read it. Whether JazzCash or EasyPaisa are accepted is decided under M-051.
- **Source:** A02-01

### M-017 — Menus reach only 7 pages: 88 of 167 pages, including Hajj, flights, hotels and all four policies, cannot be reached from the home page

- **1. Issue:** Menus reach only 7 pages: 88 of 167 pages, including Hajj, flights, hotels and all four policies, cannot be reached from the home page
- **2. Affected page or component:** Unreachable from home: /about, /hajj-packages, /flights, /hotels, /transport, /group-tickets, /plan, /reviews, 4 /info policy pages, 12 /travel-agency-in-<city>, 12 /umrah-packages/<city>, 19 of 20 /visas/<country>, /umrah-cost-from-pakistan, /umrah-visa-assistance, /travel-assistant, /services and its 8 sub-pages, 19 /apply-visa pages, /account, /news
- **3. Responsible specialist:** Technical SEO (Agent 07); Business Strategy & Model (Agent 01); UI/UX (Agent 03); On-page SEO & Keyword Strategy (Agent 08); Conversion Rate Optimization (Agent 15); Google Search & Indexing (Agent 12)
- **4. Actual evidence:** Crawl map computed from every <a href> in evidence/inventory.json (header, footer, tab bar and content), excluding the 6 redirect stubs and the 404 page as starting points: home 1 page; 1 click 22 pages; 2 clicks 45; 3 clicks 2; 4 clicks 9; not reachable at all 88 of 167 (53%). I repeated it on the pages as a browser renders them (all 168 pages, local copy): scripts add no internal link on any page, so the result is the same for a crawler that runs scripts. 40 of the 88 have no link from any real page (INVENTORY.md lists 38; /about is linked only from the redirect stub /about-mavensfly, which the server never serves, and /hajj-packages only from the 404 page). The other 48 sit in closed groups that only link to each other: each /umrah-packages/<city> and its /travel-agency-in-<city> (24 pages), the four /info pages, /services with its 8 sub-pages and the four pages only they link to (/flights, /hotels, /transport, /group-tickets), /visas/schengen with five country pages, and /plan (linked only from /about). Cause: the header, footer and tab bar on all 168 pages link to the same 7 pages only (/, /umrah-packages, /visas, /visas/saudi-arabia-umrah, /track, /faqs, /contact), and the home page links to 22 pages in total. 58 of the 133 sitemap URLs (44%) are among the unreachable pages, so the sitemap is the only way a search engine can find them. grep confirms: href="/hajj-packages" appears in 1 file (404.html), href="/about" in 1 file (the redirect stub), href="/visas/uae" and href="/reviews" in 0 files. Related: A01-06 gives the business view of the same gap and A08-01 the keyword view (its 89 of 168 counts the 404 page); this entry adds the click-depth map, the closed groups and the simulated link plan.
  - `site:index.html:104` — "<a href="/umrah-packages">Umrah Packages</a> <a href="/visas">Visas</a> <a href="/track">Track</a> <a href="/faqs">FAQ</a> <a href="/contact">Contact</a>"
  - `site:index.html:434` — "<h4>Services</h4> <a href="/umrah-packages">Umrah Packages</a> <a href="/visas/saudi-arabia-umrah">Umrah Visas</a> <a href="/visas">Visit Visas</a> <a href="/track">Track</a>"
- **5. Current condition:** A visitor or a search engine that starts on the home page and follows links can reach 79 pages. The other 88, including Hajj, About, the privacy and refund policies, every city page and 19 of the 20 visa country pages, can only be found by typing the address or, for 58 of them, through the sitemap file.
- **6. Why it is a problem:** Search engines judge how important a page is largely by the links that point to it from the rest of the site. A page with no links gets found late, re-checked rarely and is treated as unimportant, so it is unlikely to rank even when its content is good. More than half of the pages written for this site, including the ones aimed at 'Umrah packages from Karachi' or 'Turkey visa for Pakistanis', are in that position. Visitors cannot reach them either.
- **7. Recommended solution:** 1) Footer on every page: replace the two repeated link columns with four groups, about 24 links: Umrah & Hajj (Umrah packages, Ramadan Umrah 2027, Hajj packages, Umrah visa, Umrah cost guide); Travel (International tours, Visit visas, Flights, Group tickets, Hotels, Transport); Help (Guides, Destinations, FAQs, Plan my trip, Track booking, Travel assistant); Company (About, Contact, All services & rates, Payment methods, Refund policy, Terms, Privacy). 2) /umrah-packages: add a row 'Umrah packages from: Lahore, Karachi, Islamabad ...' linking the 12 city pages. 3) /about (or /contact): add 'Travel agency in: ...' linking the 12 city pages. 4) Link /umrah-visa-assistance from /visas/saudi-arabia-umrah and /ramadan-offer from /ramadan-umrah-packages-2027. 5) The visa hub fix is issue A07-02. I simulated exactly this link set on the current link graph: all 134 pages meant for Google end up within 2 clicks of the home page (39 pages at 1 click, 94 at 2) and none is unreachable.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** The pages already written for city, visa, Hajj, flights and hotel searches get a real chance to be found and ranked, and visitors can finally reach the policies and the About page from anywhere.
- **10. Expected technical or SEO benefit:** Every indexable page gets internal links and a click depth of 2 or less; the sitemap stops being the only discovery route for 44% of its URLs.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 2, approval pack B2)
- **Independent re-check:** 6 confirmed; 1 confirmed with corrections (of 7 specialist findings merged here)
- **Chief Auditor's ruling:** Four specialists crawled the site and agree (one counts 89 of 168). The policy pages and the trip planner having no links are the same cause and the same fix, so they are merged here. The planner saying 'Plan received' after a failed save belongs to M-002. The Hajj page must be corrected (M-049) before a menu points to it. The indexing specialist, confirmed by its skeptic, adds that the About page, the only page that names a person, has no link from any live page, and that the footer links 'Track' twice. A 'Company' column in the footer belongs with proposal B2. The policy wording (M-012) is approved before those links go live.
- **Merged from:** A07-01 (Technical SEO): 88 of 167 pages cannot be reached by links from the home page; 40 have no link from any page; A01-06 (Business Strategy & Model): 88 of 167 pages cannot be reached from the home page — including flights, hotels, transport, group tickets, Hajj and the planner; A03-04 (UI/UX): The menus link to only 7 pages; 88 of the 167 real pages cannot be reached by tapping from the home page; A08-01 (On-page SEO & Keyword Strategy): 89 of 168 pages cannot be reached by links from the home page — including most pages built for priority searches; A15-15 (Conversion Rate Optimization): Refund, terms, privacy and payment pages are linked from no other page — not from the footer and not from the payment step; A15-16 (Conversion Rate Optimization): The trip planner is the best lead capture on the site, yet only the About page links to it; it says 'Plan received' even if the save failed; A12-03 (Google Search & Indexing): The About page has no link from any live page; the footer on every page links 'Track' twice and no page that says who runs the business

### M-018 — Visa hub hides the fees the site publishes: 19 of 20 country cards only open WhatsApp and the 19 application forms have no link

- **1. Issue:** Visa hub hides the fees the site publishes: 19 of 20 country cards only open WhatsApp and the 19 application forms have no link
- **2. Affected page or component:** /visas (hub), 19 of 20 /visas/<country> pages and all 19 /apply-visa/<country> pages
- **3. Responsible specialist:** UI/UX (Agent 03); Business Strategy & Model (Agent 01); Technical SEO (Agent 07); On-page SEO & Keyword Strategy (Agent 08); Conversion Rate Optimization (Agent 15); Competitor & Market Intelligence (Agent 19); AIO & AI Search Readiness (Agent 11)
- **4. Actual evidence:** Rendered /visas at phone width (scratchpad/agents/03/t06_visa.cjs, logs/t06_visa.log): links to country pages = only /visas/saudi-arabia-umrah; links to /apply-visa = 0. The UAE card reads 'Visit visa — requirements, fees and processing time confirmed on enquiry.' with 'Enquire on WhatsApp →'. Yet /visas/uae has a full fee table (30 days single entry PKR 27,000 …), a document list and questions, and /apply-visa/uae has a working three-step form with 'Decide with our team (recommended)' as the default payment choice. /visas/uae describes 'Apply — 3 steps' in detail but its only buttons are 'Apply on WhatsApp →' and 'All 19 countries →'; it has no link to /apply-visa/uae. evidence/INVENTORY.md shows inbound links '0 / 0' for /visas/uae and for every /apply-visa page. Screenshot: scratchpad/agents/03/shots/proof-05-visa-cards-no-fee-whatsapp-only.jpg.
  - `site:visas/index.html:139` — "Other countries’ fees and processing times are confirmed when you enquire — they are never guessed on this page."
  - `site:assets/js/main.js:224` — "Visit visa — requirements, fees and processing time confirmed on enquiry."
- **5. Current condition:** Someone who wants a Dubai visa sees a card with no price and no requirements and must start a WhatsApp chat to learn anything. The pages that answer their questions, and the form that would take their application, exist but cannot be reached.
- **6. Why it is a problem:** Visit visas are a price-comparison purchase. A competitor who shows the fee wins the click. You have already written the fee pages; they are simply not connected. Staff also answer the same 'how much, what documents' questions by hand.
- **7. Recommended solution:** On each card show the country, 'from PKR …', processing time and a 'Fees & requirements' button to /visas/<country>. On each country page make 'Apply online — 3 steps' the main button (to /apply-visa/<country>) with 'Ask on WhatsApp' beside it. Map the odd ones: France, Germany, Greece, Italy and Spain use the Schengen form; Cambodia, Oman, Sri Lanka and Vietnam have a form but no fee page yet. First decide whether you want online visa applications at all (see owner questions).
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Visa visitors see prices immediately and can apply without waiting for a chat reply; fewer repetitive WhatsApp questions.
- **10. Expected technical or SEO benefit:** Connects 38 orphan pages to the site structure.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 2, approval pack B5)
- **Independent re-check:** 4 confirmed; 1 confirmed, relabelled; 1 confirmed with corrections; 1 not yet re-checked (of 7 specialist findings merged here)
- **Chief Auditor's ruling:** Six reports of one defect, kept separate from the menus (M-017) because the fix is in the visa cards, not the navigation. The proposal links each card to its country page; printing a 'from' fee on the cards and linking the application forms wait for the owner to confirm the fees and that those forms are meant to be public. The list shown twice is M-058. The AI-readiness specialist proposes one plain table on the hub (country, fee from, processing time, date checked). Accepted as the form the fees should take once the owner has confirmed them (M-048): today the hub repeats 'confirmed on enquiry' 19 times. The skeptic relabelled the primary's approval a business decision for the fees and the public forms; the card links in proposal B5 remain a visual approval.
- **Merged from:** A03-05 (UI/UX): Visa hub hides the 19 country pages that list fees and the 19 application forms; every country card only says 'Enquire on WhatsApp'; A01-07 (Business Strategy & Model): Visa hub hides the fees the site already publishes and never links to the country pages or the working apply flow; A07-02 (Technical SEO): Visa hub sends 19 countries to WhatsApp instead of its own country pages; 19 visa pages and 19 application pages get no link from it; A08-02 (On-page SEO & Keyword Strategy): Visas page sends 19 of its 20 country cards to WhatsApp instead of the country pages, and lists every country twice; A15-10 (Conversion Rate Optimization): Visa hub shows a fee for the Umrah visa only; the 19 working application forms and 13 visa fee pages are linked from nowhere; A19-03 (Competitor & Market Intelligence): MavensFLY's Dubai visa fee (PKR 27,000) undercuts Trips.pk (50,000) and Travels Scope (40,000+), but the page that shows it has no link; A11-07 (AIO & AI Search Readiness): Opportunity: one visa table on /visas (20 countries, fee, processing time). The hub tells machines 'confirmed on enquiry' 19 times

### M-019 — Umrah packages page: 7 of the 10 'packages' are tours, the city filter does nothing and the first package is 1.6 phone screens down

- **1. Issue:** Umrah packages page: 7 of the 10 'packages' are tours, the city filter does nothing and the first package is 1.6 phone screens down
- **2. Affected page or component:** /umrah-packages
- **3. Responsible specialist:** UI/UX (Agent 03); On-page SEO & Keyword Strategy (Agent 08); Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Local test (scratchpad/agents/03/t02_umrah.cjs, logs/t02_umrah.log): tapping the 'Karachi' chip changes only the chip; the list is identical (same HTML length, '10 of 10 packages shown'). In the code the city choice is stored and never used. The page titled 'Umrah packages, all-in.' lists Economy, Executive and VIP Umrah followed by seven tours (Baku, 4 Countries, Turkey, Dubai, Maldives, Malaysia, Thailand). The search-and-filter panel is 693 px tall on a phone; the first package starts at y = 1389 (844 px screen) and y = 988 on desktop. Filters reset when the visitor opens a package and comes back. Searching 'hajj' gives 'No packages match those filters' with no pointer to the Hajj page. The header says 'Departures from 11 cities'; the filter offers three; the site has twelve city pages. Screenshot: scratchpad/agents/03/shots/proof-15-karachi-chosen-list-unchanged.jpg.
  - `site:assets/js/main.js:201` — "chipGroup('priceChips','price'); chipGroup('durChips','dur'); chipGroup('cityChips','city');"
  - `site:assets/js/main.js:164` — "if(fState.price==='lt300'&&p.price>=300000) return false;"
- **5. Current condition:** Visitors must scroll past a search box, a sort menu and twelve filter buttons to see three Umrah packages, and one of the filters is a dummy.
- **6. Why it is a problem:** With three products a filter system is a cost, not a help. A control that does nothing teaches visitors that the page does not work.
- **7. Recommended solution:** Show the three Umrah packages first, side by side or stacked, as a comparison: price, days, hotel class, transport, who it suits. Remove search, sort and the city filter; link 'Departing from another city?' to the city pages. Move the seven tours to the Tours page and leave one line: 'Looking for a holiday tour? See tours →'.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** The three packages and their prices are visible at once and easy to compare.
- **10. Expected technical or SEO benefit:** Less script on the page; no dead control.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 3 confirmed; 1 confirmed, relabelled (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: usability, design and search specialists describe the same page and the same remedy (show the three Umrah packages first, move the tours to /tours, remove the dummy filter, give the page a descriptive heading). Rated High once and Medium twice: ruled High because every menu and 61 pages point here. The full new layout proposed by the design specialist is not accepted as a whole; keep the cards, which work, and change only what is listed.
- **Merged from:** A03-15 (UI/UX): Umrah packages page: 'Departure city' filter does nothing, 7 of 10 'Umrah packages' are tours, first package is 1.6 screens down; A08-05 (On-page SEO & Keyword Strategy): Umrah packages page — the most-linked sales page — has a slogan for a heading, no sub-headings, 7 tours mixed in and its 6 questions hidden; A04-11 (Creative Director & Visual Design): Umrah packages page: on a phone the search-and-filter panel fills a whole screen and the first package appears 1.6 screens down; A04-16 (Creative Director & Visual Design): Proposed Umrah packages page layout, section by section, for phone and desktop

### M-020 — The site never appeared in 24 searches on 2 Dec 2026, and no Search Console reading is on record since the site was replaced

- **1. Issue:** The site never appeared in 24 searches on 2 Dec 2026, and no Search Console reading is on record since the site was replaced
- **2. Affected page or component:** Whole site; Google Search Console (not connected)
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08); Branding & Corporate Identity (Agent 02); Google Search & Indexing (Agent 12)
- **4. Actual evidence:** I ran 24 searches with a US-based web search tool (19 customer queries such as "Umrah packages from Lahore", "Ramadan Umrah package 2027 Pakistan", "Dubai visa price in Pakistan", "travel agency in Lahore", "15 days Umrah package from Pakistan price", and 5 brand or site checks such as "MavensFly Travel and Tours Lahore" and the exact title of the Ramadan page). mavensflytravel.com was in none of the result lists. Results were dominated by https://www.trips.pk/umrah/umrah-packages-lahore/ and other trips.pk pages, https://www.ilmkidunya.com/umrah-packages/lahore, blog.wego.com guides, pakobserver.net and arynews.tv price articles and apricottours.pk visa pages. Each query, the sites returned and the kind of page that led is listed in the report (section "Priority searches"). This is an observation, not a ranking report: the tool is not Google, is not located in Pakistan and shows about 15–20 results. I also tried to read Bing and Google result pages directly; both returned no results to an automated reader even for a control query, so index status is not measured. Related findings by colleagues: A13-14 found that a search for the business name still shows old-site addresses, and A13-10 could not find the Google Business Profile from outside; A18-16 lists the accounts the owner needs to open. Correction from the independent re-check: Remove 'A13-14 found that a search for the business name still shows old-site addresses': the check of A13-14 could confirm only that two old addresses return 'Page not found' on the live site. Add: of the 24 searches, the 'site:' search and the one-word 'mavensfly' search were not understood by the tool and show nothing either way. The rest of the evidence stands and was reproduced for two brand searches on 3 Dec 2026.
- **5. Current condition:** There is no evidence available to this audit that the site is visible for any priority search, including its own name. Whether Google has indexed the pages, and what they rank for in Pakistan, is unknown.
- **6. Why it is a problem:** Every recommendation here assumes Google has the pages. If it does not, indexing is the first job (another specialist covers it). And before merging or redirecting any page, the owner needs to know which addresses already earn clicks.
- **7. Recommended solution:** Owner connects Google Search Console for mavensflytravel.com (and Bing Webmaster Tools), then: 1) check Pages → Indexed count against the 133 sitemap addresses; 2) export Performance → Queries and Pages for the last 3 months; 3) search Google on a phone in Pakistan for "mavensfly" and for "Mavens Fly travel Lahore" and note what appears; 4) share the exports so the keyword map can be updated with real positions before any redirect is made.
- **8. Priority:** High — Needs information from the owner
- **9. Expected business benefit:** Replaces guesswork with facts about what customers actually search and click.
- **10. Expected technical or SEO benefit:** Baseline of indexed pages, queries and positions; safe choice of which duplicate address to keep.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Google
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 4 confirmed with corrections (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists searched with a US-based tool and neither found the site; this is an unknown, not a proven fault, because Google Pakistan could not be queried. The indexing specialist supplies the remedy, a 12-step Search Console checklist the owner can do on a phone; its skeptic corrected one point (16 November is the last reading written down in the project, not proof of when the owner last looked). Its seven-day 'indexing sprint' is accepted as the order of work, not as a separate finding: publish batch 1 first, then resubmit the sitemap and ask Google once to re-read ten key pages. Repeated requests do not help and no result can be promised.
- **Merged from:** A08-16 (On-page SEO & Keyword Strategy): In 24 searches on 2 Dec 2026 the site never appeared, not even for its own name — Google Pakistan could not be checked from here; A02-08 (Branding & Corporate Identity): What customers find when they search the brand name is unknown; one public profile shows another spelling and 'Founded Jan 2022'; A12-01 (Google Search & Indexing): Which pages Google holds is unknown: the last Search Console reading recorded in the project is 16 Nov, before the site was replaced on 21-28 Nov; A12-09 (Google Search & Indexing): Seven-day indexing sprint: publish the ready fixes, resubmit the sitemap, ask Google to re-read 10 key pages, then watch, not chase

### M-021 — The Google Business Profile could not be found or checked from outside: the owner must confirm it exists and complete the checklist

- **1. Issue:** The Google Business Profile could not be found or checked from outside: the owner must confirm it exists and complete the checklist
- **2. Affected page or component:** Google Business Profile (inside the owner's Google account)
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** Web research on 2 Dec 2026 (full log: web-research-log.txt in my scratch folder). Seven searches for the business name in its different spellings, for its phone number, and for the name with 'reviews', 'Google Maps', Trustpilot, Tripadvisor and BusinessList: no Google profile, map listing, review page or directory entry appeared — only the company's own pages and one job-board profile (https://www.mustakbil.com/companies/company/138370). Two general searches ('travel agency Township Lahore Umrah packages Maulana Shaukat Ali Road' and 'best Umrah travel agents in Lahore 2026') did not return MavensFLY. The search tool is a general web index, not Google Pakistan, and Google Maps itself returns only a script shell to audit tools, so this is 'not found in search', not 'does not exist'. The owner's to-do file says 'Your profile already exists (5★, verified)' (docs/OWNER-TODO.md line 133) — a note in the repository that I could not see for myself.
  - `console:docs/OWNER-TODO.md:133` — "Your profile already exists (5★, verified). It just needs a description, regular posts, and more reviews."
- **5. Current condition:** Unknown. The profile may be live and verified; I cannot see its name, category, map pin, hours, photos, description or reviews, and I cannot see where MavensFLY ranks on the map in Lahore.
- **6. Why it is a problem:** For 'travel agent near me' and 'Umrah agent in Lahore', Google shows a map with three businesses before any website. Only the profile can put MavensFLY there; the website can only support it. An unfinished profile, or one whose details differ from the website, wastes the one real advantage the business has: an actual office.
- **7. Recommended solution:** The owner opens the profile and works through the checklist in my report (section 'Google Business Profile checklist'). In short: confirm it is verified and who owns it; the name exactly as on the signboard, with no city or keywords; first category 'Travel agency'; the exact address with the pin on the building; real hours (none if visits are strictly by appointment); phone +92 325 7359610; the website link; services with the same prices as the site; a truthful description; ten or more real photos including the building and signboard; a weekly post; the review routine from A13-09; and a check for duplicate profiles. Do NOT add Karachi, Quetta, Peshawar or other distant cities as a service area: Google's guideline is that a service area should not extend farther than about two hours' drive from where the business is based, and it is meant for businesses that travel to their customers. Say 'we serve customers across Pakistan by WhatsApp and courier' in the description and in posts instead, and never add an address for a city without an office. Then send screenshots, or add a manager, so the website can be matched to it.
- **8. Priority:** High — Needs information from the owner
- **9. Expected business benefit:** A complete, accurate profile is the single biggest lever for local enquiries, and it costs nothing.
- **10. Expected technical or SEO benefit:** The website structured data can then be matched to the profile exactly: name, address, map pin, hours and Maps link.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Google
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Unknown, not a proven fault. Kept apart from the general list of accounts to inspect (M-096) because for a walk-in office in Lahore this profile is the main local listing and the review routine (M-014) depends on it.
- **Source:** A13-10

### M-022 — 11 'Travel agency in <city>' pages say MavensFLY is a local agency in cities where it has no office; 88-94% of their text is repeated

- **1. Issue:** 11 'Travel agency in <city>' pages say MavensFLY is a local agency in cities where it has no office; 88-94% of their text is repeated
- **2. Affected page or component:** /travel-agency-in-bahawalpur, -faisalabad, -gujranwala, -islamabad, -karachi, -multan, -peshawar, -quetta, -rawalpindi, -sargodha, -sialkot (the Lahore page is fine)
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08); Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** Each page opens "MavensFly is a <City> travel agency…", is headed "Travel agency in <City>.", talks of "our <City> agency" and "our <City> desk", and 6 of the 12 descriptions begin "Best Umrah and travel agency in <City>". Lower down the same pages admit "Our registered office is in Lahore". My own comparison of the page texts in evidence/main_text.json, with the city name neutralised, gives a median similarity of 0.62 (highest 0.73) across the 12 agency pages — one template with the name swapped — against 0.37 for the 12 Umrah city pages, which carry real local detail. About 23% of each agency page repeats the same city's Umrah page. In evidence/inventory.json each agency page is linked only from its own Umrah city page and the reverse. All 12 are in sitemap.xml. Google's published spam policy (https://developers.google.com/search/docs/essentials/spam-policies, read 2 Dec 2026) lists under "Doorway abuse": "Having multiple domain names or pages targeted at specific regions or cities that funnel users to one page". Related findings by colleagues: A13-01 and A13-02 report the local-office claim and the repeated text; A07-11 and A13-03 report the hidden business data on these pages. What this report adds: the competition with the Umrah city pages and the redirect target for each page.
  - `site:travel-agency-in-karachi/index.html:137` — "MavensFly is a Karachi travel agency for Umrah, international tours and visit visas"
  - `site:travel-agency-in-karachi/index.html:21` — "content="Best Umrah and travel agency in Karachi: packages, visit visas, tours, flights and hotels from our team."
- **5. Current condition:** Someone in Karachi who searches for a local travel agency and opens this page is told MavensFLY is a Karachi agency, then learns near the bottom that the office is in Lahore. The stronger "Umrah packages from Karachi" page covers the same ground honestly.
- **6. Why it is a problem:** A local-office claim that is not true is a trust problem with customers and a risk with Google, whose spam policy names city-targeted pages that funnel to one place. "Best" is a claim the site cannot support. And two pages per city compete with each other for "Umrah Karachi" searches.
- **7. Recommended solution:** Owner decision between two honest options. Preferred: keep /travel-agency-in-lahore (real office) and permanently redirect the other 11 to the matching /umrah-packages/<city> page, moving any unique sentence across first. Alternative: keep them but rewrite the title, heading and first sentence as "Serving <City> from our Lahore office — on WhatsApp and by courier", delete "Best", "our <City> agency" and "our <City> desk", and cut each to what is genuinely different for that city. Do not add more city pages.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** No customer feels misled about where the office is; the Lahore page becomes the single, credible local page.
- **10. Expected technical or SEO benefit:** Removes a doorway-page pattern and halves the number of pages competing for each city search.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections; 1 confirmed (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Search and local specialists reached the same verdict: keep the Lahore page and fold the other 11 into the matching 'Umrah packages from <city>' pages, or at least reword them as 'served from Lahore' this week. This is a doorway-page risk as well as an accuracy problem. The hidden business data on the same pages is a separate technical fix (M-069).
- **Merged from:** A08-07 (On-page SEO & Keyword Strategy): 11 "Travel agency in <city>" pages present MavensFLY as a local agency where it has no office, and compete with the Umrah city pages; A13-01 (Local SEO & Google Business): Eleven city pages say MavensFLY is a local travel agency in cities where it has no office; A13-02 (Local SEO & Google Business): The 11 non-Lahore 'travel agency in <city>' pages are 88–94% repeated text and nothing links to them: merge them

### M-023 — Photos are far bigger files than a phone needs: one size, JPEG only; the Kaaba banner is 323 KB on 33 pages

- **1. Issue:** Photos are far bigger files than a phone needs: one size, JPEG only; the Kaaba banner is 323 KB on 33 pages
- **2. Affected page or component:** All 12 photos in /assets, used by 724 <img> tags on 168 pages; worst on /, /umrah-packages, /destinations and the 14 /umrah-packages/<city> pages
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** inventory.json: 724 <img> tags, none has srcset, none sits in a <picture>, every photo is a JPEG in one size. kaaba-hero.jpg is 323,155 bytes (1200x810) and is the top picture on 33 pages (sweep.json, phone); kaaba-card.jpg is 218,293 bytes. sweep.json: pictures downloaded on a phone first view: median 270 KB per page, 1,168 KB on /, 1,114 KB on /umrah-packages, 921 KB on 12 city pages; 37 pages over 500 KB. Lighthouse (live, phone) "Improve image delivery" estimates 94 to 932 KiB wasted per tested page. I re-exported every photo in the scratch folder with ffmpeg/libwebp: a phone-shaped crop of the hero (540x810, the strip a phone actually shows) is 129 KB against 323 KB; a plain same-size WebP of the hero saves only 1.5% (318 KB), so a "convert to WebP" switch alone will not fix it. Card photos at 640 px wide: madinah 71 to 23 KB, office 104 to 25 KB, visa-paris 99 to 37 KB. My before/after test: a private copy of the site with the fix applied (in the audit scratch folder, nothing published), served by the same nginx setup over HTTP/2, Lighthouse 12.8.2 phone preset with applied slow-4G throttling (1.47 Mbps, 562 ms added per request, processor slowed 4x), Tag Manager blocked, median of 3 runs. Lab numbers, not real visitors. Step "smaller pictures" (includes the smaller logos of A06-04): LCP 6.6 to 2.6 s on /, 7.2 to 2.7 s on /umrah-packages, 2.3 to 1.9 s on /package/umrah-economy-15. Phone and desktop screenshots of the patched copy matched the original (scratch shots home-m-a0.jpg / home-m-a5.jpg).
  - `evidence:SWEEP.md:228` — "`/assets/kaaba-hero.jpg`: file 1200x810, shown 390x837 on a 390px screen (57 pages, e.g. `/`)"
  - `evidence:LIGHTHOUSE.md:112` — "- performance: Improve image delivery (Est savings of 932 KiB)"
- **5. Current condition:** Every photo exists once, as a JPEG, and every screen downloads that same file. A phone showing a 340 px wide card downloads the 900 px file; a phone showing the middle strip of the Kaaba photo downloads all 1200 px of it. On desktop the opposite happens on some pages: a 422 px or 563 px wide photo is stretched across a 1440 px banner (/hotels, /transport).
- **6. Why it is a problem:** The top picture is the last big thing to appear on every page. On a slow phone connection its size decides how long the visitor looks at a dark box. This was the largest single gain in my test: the top picture appeared 4.0 s sooner on the home page and 4.6 s sooner on the packages list.
- **7. Recommended solution:** One-time picture job for the 12 photos. (1) Export each as WebP in two widths (640 px and full width) and add srcset and sizes to every card image. (2) For the banner at the top of each page add a phone version (a portrait crop of the same photo, about 540x810) with <picture><source media="(max-width:480px)">, plus one CSS line `.hero-bg picture{display:contents}`. (3) Re-export the three busiest files (kaaba-hero, kaaba-card, kaaba-vip) from the original high-resolution photo at moderate quality; the dark overlay hides the difference. (4) Change the same file names inside assets/js/main.js and assets/js/group-e.js, because those scripts set image addresses again after the page loads (see A06-10). Approve with before/after screenshots.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** The first screen of the home page and the packages list shows its picture several seconds sooner on slow mobile data, which is when visitors decide to stay or leave; mobile data use per page falls by more than half.
- **10. Expected technical or SEO benefit:** Lab LCP on the two heaviest templates moves from 6.6-7.2 s to about 2.6 s under applied slow-4G throttling; image transfer on / falls from 832 KB to 530 KB after lazy-loading and re-export.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Partly fixed, live since 4 December 2026 (release 4, design round 2 S1): lighter AVIF files for 10 of the 12 photographs and a phone-size Kaaba banner, with the JPEGs kept as the fallback. Still open: each photograph except the Kaaba banner comes in one size; on 34 pages the banner photograph is still the old JPEG: on 32 because a script also sets or draws that photograph (the 19 visa application pages, including the 323 KB Kaaba banner on the Saudi Umrah application, the three Umrah package pages, eight service pages, /news and /book/umrah-executive-10), as is the page's own package photograph on the booking pages, and on /hotels and /transport because the clock-tower and car photographs have no lighter file
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The largest single gain in the specialist's own test: the top picture appeared 4.0 s sooner on the home page. These are lab figures, not real-visitor data. Re-exported pictures must be compared side by side before release, hence the approval.
- **Source:** A06-01

### M-024 — The top picture is marked 'load last' on 166 pages, and 9 home-page pictures below the first screen all load at once

- **1. Issue:** The top picture is marked 'load last' on 166 pages, and 9 home-page pictures below the first screen all load at once
- **2. Affected page or component:** Every page except the home page: 166 pages plus 404.html (the <img> inside <div class="hero-bg">)
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** Source: 167 HTML files have loading="lazy" on the hero image; only index.html has fetchpriority="high" and no lazy. sweep.json: the hero image is the largest painted element on all 168 pages. Lighthouse (live, phone) fails "Largest Contentful Paint image was lazily loaded" in 25 of 28 runs, i.e. on all 15 tested pages other than the home page, and the "LCP request discovery" check. lighthouse-raw/package__umrah-economy-15-mobile-2.json network-requests: site.css, both logos and the scripts are requested at 504-506 ms, the hero madinah.jpg only at 833 ms, after the Google Fonts stylesheet has finished at 764 ms. Across the inner-page runs the measured wait before the hero request starts is 294-531 ms even with no throttling, against 12-38 ms on the home page. My before/after test: a private copy of the site with the fix applied (in the audit scratch folder, nothing published), served by the same nginx setup over HTTP/2, Lighthouse 12.8.2 phone preset with applied slow-4G throttling (1.47 Mbps, 562 ms added per request, processor slowed 4x), Tag Manager blocked, median of 3 runs. Lab numbers, not real visitors. Removing lazy and adding fetchpriority="high": LCP 3.2 to 2.7 s on /package/umrah-economy-15. On /umrah-packages the rig showed no change (7.7 to 7.9 s) because its 323 KB hero dominates and the rig shares bandwidth equally between files; real networks give a high-priority image precedence.
  - `site:package/umrah-economy-15/index.html:132` — "<div class="hero-bg"><img id="dHeroImg" src="/assets/madinah.jpg" alt="Al-Masjid an-Nabawi in Madinah at golden hour" loading="lazy"></div>"
  - `site:umrah-packages/index.html:132` — "<div class="hero-bg"><img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" loading="lazy"></div>"
- **5. Current condition:** On every page except the home page the banner photo carries loading="lazy". The browser therefore waits until both stylesheets have arrived and the layout is known before it even asks for the photo, while the two logos and the scripts are fetched first.
- **6. Why it is a problem:** The banner photo is the biggest thing on the first screen of every page. Starting it late adds a delay to every landing page that Google sends visitors to (packages, visas, city pages, guides).
- **7. Recommended solution:** In all 167 files change the hero <img> from loading="lazy" to fetchpriority="high" (exactly what index.html line 126 already does). A search-and-replace on `<div class="hero-bg"><img`; nothing visible changes.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Every landing page other than the home page shows its banner sooner, most on slow connections; this is the cheapest sitewide speed fix.
- **10. Expected technical or SEO benefit:** Passes the Lighthouse "LCP image lazily loaded" and "LCP request discovery" checks on every template; removes 0.3-0.5 s of resource load delay measured unthrottled and 0.44 s of LCP on the package page in the lab rig.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 2 not yet re-checked (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two reports of the same loading attribute used the wrong way round; fixed together.
- **Merged from:** A06-03 (Pre-rendering, SSR & Frontend Performance): The top picture is marked "load last" on 166 of 167 pages, so the largest element starts downloading late; A06-02 (Pre-rendering, SSR & Frontend Performance): Home page downloads 1.17 MB of pictures at once: 9 pictures below the first screen are not lazy-loaded

### M-026 — Home page first screen on a 360 px phone shows no price and no button, and the main button is dark navy on a dark photograph

- **1. Issue:** Home page first screen on a 360 px phone shows no price and no button, and the main button is dark navy on a dark photograph
- **2. Affected page or component:** 58 pages: the home hero button 'WhatsApp Enquiry' and the home Ramadan band button; the closing call-to-action panel on /guides and all 26 guide pages ('Ask our travel assistant'), the 4 /info policy pages ('WhatsApp us'), the 12 /umrah-packages/<city> pages ('Get a quote on WhatsApp'), the 12 /travel-agency-in-<city> pages ('WhatsApp our <city> desk'), /ramadan-offer and /ramadan-umrah-packages-2027.
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04); UI/UX (Agent 03); Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Measured on the local copy on 2 Dec 2026 (script ring.cjs in my scratch folder): the button's fill colour rgb(16,39,72) was compared with the pixels just outside the button. 'WhatsApp Enquiry': contrast 1.17 to 1 on a 390 px phone and 1.10 to 1 at 1440 px; 100% of the surrounding pixels are under 3 to 1, the level accessibility guidelines ask for the shape of a button. 'See Ramadan packages': 1.41 to 1 (phone), 1.84 to 1 (desktop). The same button on a white card ('Check options') measures 14.94 to 1. Visible in screenshots home--mobile-fold.jpg, home--desktop-fold.jpg and home--desktop-s06.jpg: only the white words can be seen, the button itself cannot. Correction from the independent re-check: Add: on the dark call-to-action panels the navy button (#102748) on the panel colour (#05101F) is 1.28 to 1. Remove the sentence that 3 to 1 is what accessibility guidelines ask for a button's shape: WCAG 1.4.11 does not require a visible boundary when the label itself is readable (it is, at 14.9 to 1). Treat this as a hierarchy and brand fault.
  - `site:assets/css/site.css:41` — ".btn-primary{background:var(--ink800);color:#fff}"
  - `site:index.html:133` — "rel="noopener">WhatsApp Enquiry</a>"
- **5. Current condition:** The site has one solid button colour, dark navy. On white cards it is strong. On the home page's first screen it sits on a photo that has been darkened to nearly the same navy, so the most important button on the site has no visible shape. The second link beside it ('View Umrah packages') is a thin underlined text link.
- **6. Why it is a problem:** The first screen of the home page is where most visitors decide what to do. The business's main way to win a customer is a WhatsApp chat, and the button that starts it is the least visible thing in the hero. A premium brand makes its one main action unmistakable.
- **7. Recommended solution:** Add an 'on dark' version of the main button and use it on every dark photo or navy band: white fill #FFFFFF with navy text #102748 (14.9 to 1), 52 px tall in the hero, 12 px corners. For WhatsApp actions use the WhatsApp button proposed in A04-13 (green with the WhatsApp mark). Make the second hero action a white outline button (1.5 px white border, white text) instead of an underlined link. Rule for the design system: a navy button is never placed on a navy or photo background. Show the owner before-and-after screenshots of the home hero and the Ramadan band at 390 px and 1440 px before publishing. Correction from the independent re-check: Apply the 'on dark' button (white fill, navy text) in one stylesheet rule that covers the home hero, the Ramadan band, .guide-cta and every panel that uses the navy gradient, so all 58 pages change together; approve screenshots of one page of each kind.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** The main call to action becomes the first thing the eye lands on after the headline; more visitors start a WhatsApp chat from the first screen.
- **10. Expected technical or SEO benefit:** Meets the 3 to 1 non-text contrast guideline for controls; one reusable button variant instead of page-by-page fixes.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 2, approval pack B1)
- **Independent re-check:** 2 confirmed with corrections; 1 confirmed, relabelled (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: one specialist measured the button (contrast 1.17 to 1), the other that at 360 by 800 no price or usable button is on the first screen. The second report also covers inner pages, which are M-025; it was rated Medium, ruled High for the home page. The proposal offers two options. The content specialist adds the words: the opening is 54 words in two sentences, quotes 'about 2 million pilgrims' with no source and spells the name a third way (M-054). Its 33-word replacement uses only facts already on the site and is offered as the text for proposal B1; the owner confirms PKR 285,000 is still the from-price, and the unsourced figure goes unless a dated source is named.
- **Merged from:** A04-01 (Creative Director & Visual Design): Home page's main button 'WhatsApp Enquiry' is dark navy on a dark photo and almost disappears; A03-11 (UI/UX): First screens show no offer and no page-specific button: home button hidden at 360×800; elsewhere the first button is 2–5.5 screens down; A14-04 (Content Strategy & Copywriting): Home page opening: 54 words in two sentences, no price, an unsourced '2 million pilgrims' figure and a third spelling of the name

### M-027 — Nothing reaches Google Analytics or Google Ads: the Tag Manager container on every page is empty, so WhatsApp and phone taps go uncounted

- **1. Issue:** Nothing reaches Google Analytics or Google Ads: the Tag Manager container on every page is empty, so WhatsApp and phone taps go uncounted
- **2. Affected page or component:** All 168 pages (Tag Manager container GTM-55QKTLFW); owner instructions in docs/OWNER-TODO.md
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18); Business Strategy & Model (Agent 01); Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Fetched the public container once: curl -s 'https://www.googletagmanager.com/gtm.js?id=GTM-55QKTLFW' on 2 Dec 2026, 22:55 UTC (HTTP 200, 332,572 bytes, container version 3). Its data block lists 0 tags and 0 triggers ("tags":[], "predicates":[], "rules":[]) and only the 5 built-in variables (page URL, hostname, path, referrer, event). No id of any tool appears anywhere in the file (searched for G-, AW-, UA-, DC-, GT-, Facebook, TikTok, Clarity, Hotjar, Bing, LinkedIn). Cross-check in evidence/lighthouse-raw: in all 34 live lab runs the browser made exactly one request to googletagmanager.com (gtm.js) and none to google-analytics.com or any ad host. The website never loads gtag.js or defines gtag, and contains no G- or AW- id (grep over all HTML and JS; the only mention of gtag is the optional wrapper in mf-analytics.js). The owner to-do sheet still says the site sends 4 signals to Google Analytics.
  - `site:index.html:19` — "})(window,document,'script','dataLayer','GTM-55QKTLFW');</script>"
  - `evidence:LIGHTHOUSE.md:82` — "Third parties: Google Tag Manager 115 KB, main thread 119 ms; Google Fonts 75 KB, main thread 6 ms; Cloudflare 10 KB, main thread 25 ms"
- **5. Current condition:** Every page downloads Tag Manager (about 115 KB; 108 to 208 ms of processing on the simulated phone in the lab runs) and then nothing happens: no page view, visitor or conversion is sent to Google Analytics, Google Ads or Meta. The old Flutter site sent these through Firebase Analytics; the new static site (cutover commits dated 28 November 2026) does not.
- **6. Why it is a problem:** You cannot see how many people visit, which pages or channels bring them, or how many enquire. Days without data cannot be recovered later. If any advert is running, it is running blind. The to-do sheet tells you to test by tapping a WhatsApp button and watching GA4 Realtime; that test now shows nothing.
- **7. Recommended solution:** Do not add another snippet: Tag Manager is already installed correctly. Inside the existing container: (1) add one Google tag with the measurement ID of the GA4 property you choose (the existing one named at lib/data/firebase/firebase_bootstrap.dart line 32, or a new one; owner decision), firing on all pages where Page Hostname equals mavensflytravel.com; (2) add GA4 event tags for booking_submit and generate_lead using Custom Event triggers with those names, passing the data layer values package_id and service; (3) test in Preview mode, publish, then mark the events as key events in GA4; (4) correct Task 1 in docs/OWNER-TODO.md.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** You see visitors, channels and conversions again, usually within a day of publishing the container.
- **10. Expected technical or SEO benefit:** The script every visitor already downloads starts doing its job, and the two events the site already pushes get a destination.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Google
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 3 confirmed; 1 confirmed with corrections; 1 added by the skeptic (of 5 specialist findings merged here)
- **Chief Auditor's ruling:** Three specialists fetched the public container and found no tags; the uncounted WhatsApp and phone taps are merged here because the fastest fix is in the same container (two click triggers), in the owner's Google account. Do the privacy wording (M-052) in the same week. Title corrected after the skeptic's re-check: Cloudflare's own visit counter does load (M-095), so what is established is that nothing reaches Google. A precaution from the analytics skeptic is merged: form-built WhatsApp links carry the visitor's name and number, so when the tag is published 'outbound clicks' must be switched off or the message text redacted, or personal details would be sent to Google against its terms.
- **Merged from:** A18-01 (Analytics, Tracking & MarTech): Tag Manager is on every page but its container is empty: no Google Analytics, ad or pixel tag is collecting anything; A01-03 (Business Strategy & Model): Nothing reaches Google Analytics or Google Ads: the Tag Manager container on every page is published empty; A15-04 (Conversion Rate Optimization): Nothing is counted: the Tag Manager container is empty and WhatsApp and phone taps are not tracked at all; A18-02 (Analytics, Tracking & MarTech): WhatsApp and phone taps, the main way customers enquire, are counted nowhere (1,098 WhatsApp links, 388 phone links); A18-91 (Analytics, Tracking & MarTech): Form-built WhatsApp links carry the visitor's name and number; GA4's default click tracking would send them to Google

### M-028 — Trip-planner leads saved by the new site carry a source record the staff console cannot read: its lead panel code throws an error

- **1. Issue:** Trip-planner leads saved by the new site carry a source record the staff console cannot read: its lead panel code throws an error
- **2. Affected page or component:** Every enquiry saved through MF.withAttribution (today: trip-planner leads from /plan); the lead detail window in the staff console
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** mf-attribution.js stores the capture time as a number (Date.now()) and copies it into the lead (lines 105 to 106 and 125 to 126). Local test E1 (scratch folder agents/18, scripts/event_test.js) captured the saved record: attribution.at = 1796252552408, with no source or campaign inside the record. The console reads every field of that record as text (attribution_labels.dart line 121) and calls that function with no guard while the lead window is being drawn (admin_leads.dart line 1081). I copied attribution_labels.dart unchanged into the scratch folder and ran it with the Dart SDK on the captured record (dart/panel_test.dart): 'THROWS: _TypeError: type 'int' is not a subtype of type 'String?' in type cast'. With the old storefront's record shape the same function returns the full panel (Came from, Type, Campaign, Ad set, Landing page, Click ID, First click). Not confirmed on the live console, which needs a staff login I did not attempt.
  - `site:assets/js/mf-attribution.js:106` — "landingPath: landingPath || (typeof location !== 'undefined' ? location.pathname : ''), at: now };"
  - `site:assets/js/mf-attribution.js:126` — "referrerHost: a.referrerHost || '', landingPath: a.landingPath || '', at: a.at };"
- **5. Current condition:** When staff open a lead that the new site saved with a source record, the function that draws the 'where did this lead come from' panel fails. In Flutter an error while drawing replaces that part of the screen with an error box, so the lead's detail window may not open properly. Even without the crash the panel would lose its 'Came from' line, because the new site does not store the source inside the record.
- **6. Why it is a problem:** Trip-planner leads carry a name and a WhatsApp number: real enquiries. If the detail window fails, staff cannot change the status, add notes or read the brief from there. And the one place that shows which advert produced a lead is unreadable for every lead from the new site.
- **7. Recommended solution:** Two small fixes. Staff console (protects records already saved): read the fields defensively, converting any value to text and accepting a number for the time. Website: keep the value stored in the browser as a number, because line 86 subtracts it to apply the 30-day rule (a text date there would break the rule and overwrite the first touch on every page load); convert it to an ISO date string only when it is copied into the lead (line 126), and put source and campaign inside that copied record as the original Attribution.toMap does. Then open one trip-planner lead saved after 28 November in the console to confirm.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Staff can open and work every lead, and can see which advert or page produced it.
- **10. Expected technical or SEO benefit:** The website and the console agree on one record shape; a malformed record can no longer break a screen.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single report, from the code and a locally captured record; the specialist says the lead window 'may not open properly' and asks for one real trip-planner lead to be opened to confirm. High because it concerns real enquiries already in the console.
- **Source:** A18-07

### M-029 — Public forms write straight into the live database unchecked: a stranger could set status, price and the server's 'resend' switches

- **1. Issue:** Public forms write straight into the live database unchecked: a stranger could set status, price and the server's 'resend' switches
- **2. Affected page or component:** firestore.rules (bookings, bookings/documents, inquiries, hotelRequests, hotelRequests/documents, payments, counters); server/triggers.js; functions/customer-email.js; functions/central-leads.js
- **3. Responsible specialist:** Security & Reliability (Agent 17); Technical Architecture & System (Agent 05)
- **4. Actual evidence:** This adds the security detail to A05-06, which already reports that the six public create rules check nothing. Read from code; nothing was sent to the live database. (1) The rules accept any field names and values on a new record: 'allow create: if true' at firestore.rules lines 283, 293, 849, 860, 880 and 968. (2) The server treats some fields on those same records as staff buttons. server/triggers.js line 341: a record carrying fanoutRetry: true is sent to suppliers again with manual: true, which the code says releases requests the owner has put on hold. Line 475: a hotel request carrying notifyCustomerRetry: true makes the server email and WhatsApp the 'customer'. functions/customer-email.js lines 104-121 take the address, the phone number and the price from the record itself. So a record written by a stranger could make the company's own mailbox and WhatsApp number send an 'approved offer' with any price to any person, if customer emails are switched on in settings (a setting I cannot see). (3) The website sends status and the total price from the browser (mf-booking.js lines 101 and 106), so both are whatever the sender says. (4) counters: line 262 lets anyone add 1 to any counter, and the same collection holds the invoice and quotation number series (server/app.js line 1203, functions/quotation-native.js line 30), so a stranger can burn invoice numbers and leave gaps. (5) functions/central-leads.js copies every field it does not recognise into the Central Leads Google Sheet (a skip list at lines 75-83, not an allow list), and I found no code that neutralises text beginning with '=' before it reaches a sheet. (6) No App Check, CAPTCHA or hidden trap field exists in the site's scripts (searched assets/js for appcheck, recaptcha, turnstile, honeypot: no match). SECURITY.md lines 52-56 call abuse protection 'a standing review item, not a finished control'. Correction from the independent re-check: In point (4) replace 'the same collection holds the invoice and quotation number series (server/app.js line 1203, functions/quotation-native.js line 30), so a stranger can burn invoice numbers and leave gaps' with: the same collection holds the voucher and quotation number series (functions/doc-number.js line 65, used at server/app.js lines 957 and 1051 and functions/quotation-number.js line 80), so a stranger can burn voucher and quotation numbers and leave gaps. The invoice allocator at server/app.js line 1228 exists but the console does not call it yet. Add to point (2): a stranger-created hotelRequests record can also carry its own pdfKey and price, and /quote-pdf/:id (server/app.js lines 842-858) will then render a company quotation PDF for it.
  - `console:firestore.rules:860` — "allow create: if true;"
  - `console:firestore.rules:262` — "allow update: if request.resource.data.n == resource.data.n + 1;"
- **5. Current condition:** Anyone who can open the website can write a booking, enquiry, hotel request, payment record or document with any contents, as often as they like, and some contents are instructions the server obeys.
- **6. Why it is a problem:** The realistic harm is not a hacker reading data; reading is well protected. It is a competitor or a bored teenager: filling the staff console with fake bookings, using up the free daily database allowance so real customers cannot book (see A17-04), making the business message its suppliers or strangers from its own WhatsApp number (WhatsApp lowers the quality rating of numbers that get blocked or reported), and leaving gaps in invoice numbers. Likelihood today: low while the site is little known, rising with every advert. Correction from the independent re-check: Replace 'using up the free daily database allowance so real customers cannot book (see A17-04)' with: running up database usage (an outage for every visitor if the project is still on the free plan, a bill if it is on the paid plan; the repository says both, so the owner must confirm which).
- **7. Recommended solution:** Three steps, cheapest first. (a) Today, in firestore.rules, for each public create list the exact fields the form sends and refuse the rest, for example on bookings: request.resource.data.keys().hasOnly([...the 17 keys mf-booking.js writes...]) && request.resource.data.status == 'paymentReview' && request.resource.data.crmStatus == 'new' && request.resource.data.requestRef.matches('^MF-REQ-[0-9]{6}-[0-9]{4}$') && request.resource.data.phone is string && request.resource.data.phone.size() < 25. The rules file already does this for hotelRequestStatus (line 337), so the pattern is in house. This alone stops fanoutRetry, notifyCustomerRetry, rowRepair, selectedQuoteId and sellingPkr arriving from outside. Limit counters to the request-number ids the public forms use and make the invoice and quotation series staff-only. Add cases to the existing rule tests in tool/rules. (b) In server/triggers.js act on the retry and repair flags only when the record's last change came from staff, and work out the price on the server from the package id. Prefix sheet values that start with =, +, - or @ with an apostrophe. (c) Turn on Firebase App Check or a Cloudflare Turnstile check on the forms, then move the forms behind the intake service in A05-20. Publishing the rules depends on A05-10 (the publishing job has been failing). Correction from the independent re-check: Keep the three steps, with these changes to step (a). Write each public create as two branches: a staff branch (the existing permission, for example hasPerm('crm.edit') on inquiries and hasPerm('procurement.manage') on hotelRequests) that stays unrestricted, OR the public branch with the field list and value checks. Build each public field list from every legitimate writer, not only the static site: mf-booking.js and mf-visa.js (the same 17 keys), the Flutter booking model (adds an optional taxPkr), mf-enquiry.js and mf-plan.js with the attribution block, and the campaign form on hotelRequests. Add rule tests in tool/rules for each real form payload and for a staff create before publishing, so no working form is refused. Limit public counter writes to the request-number ids and make every other counter staff or server only. Steps (b) and (c) as written.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Fake records cannot trigger messages to suppliers or customers, block real bookings or spoil invoice numbering.
- **10. Expected technical or SEO benefit:** Field-level validation on every public write; server control flags unreachable from outside; counters split by purpose.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections; 1 confirmed, relabelled (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Architecture and security specialists read the same six open rules; merged, with the security report as primary because it gives the exact rule change. Read from code and not tested against the live database (the audit rules forbid it), and the live rules may be older than the file (M-031), so it is ruled High, not Critical; it is the first security job. The larger intake-service proposal is M-143. Approval changed: the rule change is invisible, but publishing rules and turning on App Check or Turnstile need the owner's Firebase or Cloudflare account (skeptic). The stricter field list must still accept every writer that exists today, including the campaign form (M-158); test each form on staging first.
- **Merged from:** A17-03 (Security & Reliability): A stranger can set the server's own switches on a new record: resend to suppliers, 'notify customer', status and price; A05-06 (Technical Architecture & System): Public forms write straight into the production database with no checks, no limits and no server in between

### M-030 — No backup of the customer database was found; on the free plan Google's backup tools are not available

- **1. Issue:** No backup of the customer database was found; on the free plan Google's backup tools are not available
- **2. Affected page or component:** Firebase project 'mavensfly' (bookings, customer documents, enquiries, finance records)
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** A search of both repositories (server/, functions/, tool/, scripts/, .github/workflows, docs/) for backup or export jobs finds none; where the word 'backup' appears in code it means backup suppliers or backup tabs in Google Sheets, not the database. The rollback runbook says a release rollback does not restore data. Several files in this repository (docs/COOLIFY-DEPLOY.md, server/index.js, .github/workflows/deploy.yml) say the project is on the free Spark plan. Firebase's documentation, read on 2 December 2026 (https://firebase.google.com/docs/firestore/backups and https://firebase.google.com/docs/firestore/use-pitr), says scheduled backups and managed export need the paid Blaze plan and point-in-time recovery needs billing enabled. I have no access to the Firebase or Google Cloud console, so the plan and any backup configured there could not be checked.
  - `console:docs/ROLLBACK-RUNBOOK.md:32` — "- It does **not** roll back Firestore data. Bookings, inquiries and"
  - `console:docs/COOLIFY-DEPLOY.md:17` — "Step 10. Firestore and Auth stay on Firebase (Spark plan); Firebase Storage and"
- **5. Current condition:** Every booking, customer document, enquiry and finance record lives in one Google database. Nothing in either repository takes a backup of it. The server does copy one row per lead into a 'Central Leads' Google Sheet, which would help rebuild a contact list but holds no documents, payments or settings and cannot restore the database. If the project is on the free plan, Google's own backup features cannot be switched on.
- **6. Why it is a problem:** A mistaken bulk delete, a faulty migration script or a compromised staff account could remove records with no way to get them back. For a business that holds customers' passports and payments this is the largest single risk to continuity.
- **7. Recommended solution:** Owner: confirm the Firebase plan and whether any backup exists. If none: either move to the Blaze plan with a small monthly budget alert and turn on daily scheduled backups, or add a nightly export job on the API server that writes a dated copy to Google Drive. Test one restore.
- **8. Priority:** High — Needs information from the owner
- **9. Expected business benefit:** The customer and booking records survive a mistake or an attack.
- **10. Expected technical or SEO benefit:** A tested restore path for the only data store in the system.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Firebase
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Unknown until the owner confirms the Firebase plan and whether a backup exists outside the repositories.
- **Source:** A05-18

### M-031 — The console's own checks have failed on every push since 2 October; changes go live anyway and database rules are not being published

- **1. Issue:** The console's own checks have failed on every push since 2 October; changes go live anyway and database rules are not being published
- **2. Affected page or component:** .github/workflows/deploy.yml in this repository (tests, build checks, rule tests, 'Deploy Firestore rules')
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** GitHub's run history, read on 2 December 2026 with $ gh api "repos/<owner>/Mavensflymainwebsitenew/actions/workflows/deploy.yml/runs?per_page=100" : the latest 100 runs (17 November to 2 December) are 68 failures and 32 cancellations, no success. The last successful run on a push was 2 October 2026 (the last success of any kind was a pull-request run on 9 November). It fails at different steps on different days: code analysis (13 and 16 November), 'Deploy hosting' (17-18 November), bundle size (24 November), the database rule tests (26-27 November), glyph and toolbar checks (30 November). The latest run (commit ea65b25) fails at step 21, 'The console stays dense'; every later step is skipped, including the rule tests and 'Deploy Firestore rules'. I reproduced it: $ node tool/build/check_density.mjs reports one problem at lib/features/admin/quotation/quotation_new_flow.dart:139. That commit's change is nevertheless live on the admin address (evidence/LIVE.md). Since 2 October there have been about 260 commits to this repository, one of which changed firestore.rules (24 November).
  - `console:.github/workflows/deploy.yml:246` — "- name: The console stays dense"
  - `console:.github/workflows/deploy.yml:313` — "- name: Every rig under tool/rules, against the Firestore emulator"
- **5. Current condition:** This repository has a long list of automatic checks that run on every push, followed by the step that publishes the database's access rules. For two months no push has passed. It stops at a different check from week to week; today it stops at a one-line spacing rule in one console screen. Everything after the failing check is skipped. The console is published all the same.
- **6. Why it is a problem:** A warning light that is always red protects nothing. Checks that were written after real incidents no longer stop anything. The one job only this workflow does, publishing the database rules, has not finished since 2 October, so the rules running in production may be older than the file in the repository. I could not read the live rules to confirm.
- **7. Recommended solution:** Fix today's failing line and get one green run. Split the workflow: checks that must block (tests, rule tests, publishing the rules) apart from style checks that may only warn. Make Coolify publish the console only after a green run. In the Firebase console, compare the live rules with firestore.rules and publish the current file. Keep the checks that earn their place and delete the rest rather than ignore them.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** The protections the business already paid for work again. The database's access rules are known to match what was reviewed.
- **10. Expected technical or SEO benefit:** A trustworthy pipeline: green means safe, red blocks; rules deployment restored; fewer noisy checks.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Read from GitHub's run history. It blocks the database-rules fix (M-029): tightened rules cannot reach production until this job runs green.
- **Source:** A05-10

### M-032 — No staging site exists, and the written deploy and rollback steps describe the old website

- **1. Issue:** No staging site exists, and the written deploy and rollback steps describe the old website
- **2. Affected page or component:** MavensflyHTML README.md (empty), docs/ROLLBACK-RUNBOOK.md, docs/COOLIFY-DEPLOY.md, README.md and docs/ARCHITECTURE.md in this repository, staging.mavensflytravel.com
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** Public DNS lookup on 2 December 2026 ($ curl -H 'accept: application/dns-json' 'https://cloudflare-dns.com/dns-query?name=staging.mavensflytravel.com&type=A') returned Status 3, no such name; evidence/LIVE.md shows no response from that host. Yet nginx.conf, mf-config.js and mf-staging-config.js all name it. The rollback runbook's first command and its admin test no longer work: curl https://mavensflytravel.com/version.txt → 404 and https://mavensflytravel.com/healthz → 404 (2 December 2026), and /admin is now a redirect. This repository's README still says the Flutter app is the public site and describes functions/ as superseded, while the API's Dockerfile copies functions/*.js into the running service. The site repository's README is 0 bytes. Site git history: 136 commits on three days; on 28 November 85 commits, 76 of them changing one file; production saving was switched on by 25 commits between 06:08 and 06:20, a page or two at a time. The design notes named in code comments (cutover runbook, wiring report, staging plan, robots fix) are in neither repository.
  - `site:nginx.conf:35` — "server_name mavensflytravel.com staging.mavensflytravel.com;"
  - `evidence:LIVE.md:388` — "| staging.mavensflytravel.com | `/` | 0 |  | 0 |"
- **5. Current condition:** There is nowhere to try a change before customers see it: the staging address in the code does not exist. Changes reach the live site one file at a time. The instructions for publishing and for undoing a bad release were written for the old Flutter website and no longer match. The public site's own repository has no description at all.
- **6. Why it is a problem:** When something breaks, the person fixing it will open a runbook whose first command returns the 'page not found' page. A change that touches 26 files is live in pieces for several minutes. Someone told that the functions folder is unused could delete code the live API needs. The business depends on what one or two people remember.
- **7. Recommended solution:** Create a staging copy: a DNS record and a second Coolify application built from a 'staging' branch (or Coolify preview deployments), marked noindex, using the staging database the code already knows about. Write the commit into /version.txt at build time. Make changes on a branch and merge once, so one change is one release. Rewrite the README files and the runbook for the real set-up: two repositories, three Coolify applications, Cloudflare in front, and where each setting lives. Put the missing design notes in a repository.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Changes are tried safely before customers see them. A bad release can be undone in minutes by following written steps.
- **10. Expected technical or SEO benefit:** Reproducible releases, a known-good rollback path, and documentation that matches production.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 added by the skeptic (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Kept separate from the missing automatic checks (M-108): this one needs a DNS record and a second application in the owner's accounts. Added by the skeptic: the staff console's own version file reads 'unknown' because Coolify does not pass the commit number to the build, so nobody can tell from outside which change is live or whether a rollback worked. One setting in the owner's Coolify account; do the same for the public site.
- **Merged from:** A05-11 (Technical Architecture & System): No staging site exists, and the written deploy and rollback steps describe the old website; A05-92 (Technical Architecture & System): The live staff console cannot say which version it is running: its version file reads 'unknown'

### M-033 — Price, bank-account and content editors in the staff console no longer change the public website

- **1. Issue:** Price, bank-account and content editors in the staff console no longer change the public website
- **2. Affected page or component:** Staff console screens (Packages & Services, Pricing, Payment details, Required documents, Visas, News, FAQ) and the public pages that show the same facts
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** Search of the public site's scripts ($ grep -n 'getDoc\|getDocs\|onSnapshot' assets/js/*.js) finds no read from the database: the site only writes bookings, documents and enquiries and calls the tracker. Prices, bank accounts, tax and discount, and the list of required documents are fixed text in the site's files. Bank account numbers are written in 20 files (main.js and the 19 /apply-visa pages). The console still has editors for all of these and the project's own documents still say staff change prices in the admin panel. Those editors still drive the old copies of the site (A05-12).
  - `console:docs/ARCHITECTURE.md:20` — "Staff edit packages/prices via admin panel, no redeploys"
  - `console:lib/features/admin/admin_settings.dart:122` — "/// Bank account details shown to customers at checkout (settings/payment)."
- **5. Current condition:** The staff console lets staff edit packages and prices, the bank accounts shown at checkout, tax and discount, the documents a customer must upload, visas, news and FAQs. The old website read all of that from the database. The new website reads none of it. Its prices, bank accounts and document list are typed into its files.
- **6. Why it is a problem:** A staff member can change a price or a bank account in the console and reasonably believe the website now shows it. It does not. With a bank account that can send a customer's payment to an account the business no longer uses. The booking page also tells customers the document list 'can change, and the current list is shown here', which is no longer true.
- **7. Recommended solution:** Now: put a plain note on those console screens ('this does not change mavensflytravel.com') or hide them, and write down in the README how a price or a bank account is changed today and who does it. Keep the bank accounts in exactly one file on the site. Later: let the console publish to the static site (A05-22), so staff edit in one place again.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Staff know what their edits change. Bank details and prices cannot differ between what staff set and what customers see.
- **10. Expected technical or SEO benefit:** Removes a silent split between the content database and the published site; one documented way to change commercial facts.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** The defect and the opportunity ('Publish to website' button) are one subject. Accepted now: label or hide the dead editors and write down how a price or bank account is really changed. The publish button is a large build and is not accepted until M-034 is done. Two more console screens have the same disconnect and are ruled elsewhere: Marketing Pages (M-158) and the Reviews tab (M-014).
- **Merged from:** A05-04 (Technical Architecture & System): Price, bank-account and content editors in the staff console no longer change the public website; A05-22 (Technical Architecture & System): Opportunity: let the staff console publish prices and content to the static site with one button

### M-034 — Each price is typed by hand into up to 45 files, and scripts silently overwrite the price written in the page

- **1. Issue:** Each price is typed by hand into up to 45 files, and scripts silently overwrite the price written in the page
- **2. Affected page or component:** 45 files for the Economy Umrah price (42 pages plus main.js, mf-booking.js, group-e.js); the same pattern for every package, visa fee and service rate
- **3. Responsible specialist:** Technical Architecture & System (Agent 05); Business Strategy & Model (Agent 01); Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** Counted with grep in the site repository: the Economy Umrah price (285,000 / 285000) appears 208 times in 45 files; Executive (425,000) 111 times in 32 files; VIP (695,000) 108 times in 32 files; the Umrah visa fee (32,000) 48 times in 21 files; the phone number 2,173 times in 175 files; the office address 398 times in 168 files. On the Economy package page alone the price appears 16 times. Test on the local copy http://127.0.0.1:8188 (script exp1.cjs): I changed 285,000 to 299,000 in the page HTML as it was delivered (not on disk) and loaded the page. The browser title said 299,000 but the four price fields on the page, the booking summary and the booking total still said 285,000, because the scripts put their own copy back. The same happened on /book/…, /apply-visa/uae, /umrah-packages and /services/umrah-packages. Separately, the Faisalabad page shows PKR 298,000 for Economy and links to the package page, which shows PKR 285,000.
  - `site:assets/js/main.js:85` — "{id:'umrah-economy-15',kind:'umrah',name:'Economy Umrah',days:15,nights:14,price:285000,"
  - `site:assets/js/main.js:128` — "$('dDur').textContent=d.dur; $('dPrice').textContent=d.price;"
- **5. Current condition:** Every price is typed by hand into many pages: titles, descriptions, the data Google reads, the visible text and WhatsApp messages. The same prices are typed again into three script files. When a package, booking, visa or service page opens, the script replaces what the page says with its own copy. There is no single list of prices.
- **6. Why it is a problem:** To change one price someone must find every copy. If the pages are changed and a script is missed, Google and the browser tab show the new price while the page and the booking total show the old one. The booking total that is saved to the staff console always comes from the script. Three city pages already show a different Economy price from the package page they link to. Wrong or mixed prices cost money and trust, and every price change is slow and risky.
- **7. Recommended solution:** Short term, no visible change: keep packages, prices, visa fees and service rates in one small data file. Make the scripts read from it and stop them overwriting what the page already says. Add an automatic check that fails when any page shows a price that is not in the list. Long term: generate the pages from that same file (A05-19). The owner should say whether per-city prices are intended; if they are, the booking form needs a departure city so the right price is recorded.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** A price change becomes one edit that cannot leave old prices behind. The price a customer sees is the price in the booking.
- **10. Expected technical or SEO benefit:** One source of truth for commercial data; three duplicated script tables removed; price drift caught automatically.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 2 confirmed; 1 confirmed, relabelled; 1 not yet re-checked (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Four reports of one cause: no single source for prices, fees and bank details. Accepted: one small data file, scripts stop overwriting the page, and a check that fails on a mismatched price; no price is changed. The full template build step one specialist recommends is a sound direction but an owner decision of several days, not required to fix this.
- **Merged from:** A05-03 (Technical Architecture & System): One price is written in up to 45 files, and scripts silently overwrite the price written in the page; A01-10 (Business Strategy & Model): Prices and bank details are typed by hand into 45+ files; the admin 'Packages' editor no longer changes the website; A05-19 (Technical Architecture & System): Recommended: one data file plus shared templates that generate the same static pages; A06-10 (Pre-rendering, SSR & Frontend Performance): Scripts hold a second copy of page content and rewrite finished pages at load, on 31 pages

### M-035 — Ramadan instalment offer: instalments run past the trip, three hotel classes share one price and the enrolment form does not exist

- **1. Issue:** Ramadan instalment offer: instalments run past the trip, three hotel classes share one price and the enrolment form does not exist
- **2. Affected page or component:** /ramadan-offer (and its search description), with knock-on to /ramadan-umrah-packages-2027
- **3. Responsible specialist:** Business Strategy & Model (Agent 01); On-page SEO & Keyword Strategy (Agent 08); Competitor & Market Intelligence (Agent 19)
- **4. Actual evidence:** The page promises 40% now and six monthly instalments of PKR 55,000, with the schedule 'confirmed on enrolment'. Calendar: Ramadan is forecast to begin on Monday 8 February 2027 (UAE Astronomy Centre forecast, reported by Khaleej Times on 22 Aug 2026 and The National on 9 Sep 2026; web search on 2 Dec 2026 for 'Ramadan 2027 start date 1448 AH') — 68 days from today. Six monthly payments starting after 2 December end around June 2027, but a 21-day trip that covers the first ten days of Ramadan is over by about 28 February. Unless the schedule is squeezed, at least four instalments (PKR 220,000 per pilgrim) fall due after the pilgrim is home. The page prices 3-Star, 4-Star and 5-Star at the same PKR 550,000. The site's own /umrah-packages/21-days-umrah page says no fixed 21-day price is published, and /hotels says Ramadan hotel rates run 2-3 times higher. Step 02 tells the customer to upload the receipt 'in the enrolment form'; the only form on the page is the general three-drop-down 'Enquire' sheet and every 'Enrol' button opens WhatsApp. evidence/inventory.json: only one page (/ramadan-umrah-packages-2027) links to /ramadan-offer.
  - `site:ramadan-offer/index.html:137` — "Pay 40% now. The rest in 6 monthly installments."
  - `site:ramadan-offer/index.html:151` — "Three hotel tiers, each PKR 550,000 per person — the same installment plan on every tier."
- **5. Current condition:** The season's headline offer makes a promise the calendar cannot keep for anyone enrolling now, prices three hotel classes identically, describes a form that is not there, and can be reached from only one other page.
- **6. Why it is a problem:** Either the business is lending about 40% of a PKR 550,000 trip per pilgrim with no stated security after travel, or the headline promise cannot be honoured. With one price for three classes every customer will ask for 5-star. An advertised price the business cannot supply is the 'bait advertising' risk the owner's own compliance notes describe. And this is the offer for the busiest ten weeks of the year.
- **7. Recommended solution:** Owner decides the real terms first: the last enrolment date, the instalment dates, whether the balance must clear before tickets are issued (or what security is taken), a price for each hotel class, and how many seats. Then rewrite the page with dates ('enrol by …, final payment by …'), remove the mention of an enrolment form or point it at the booking form, add the terms to the refund policy, and link the offer from the home page and menu while it is open. Take it down the day it closes.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** A Ramadan offer the business can actually honour and collect on, in front of every visitor during the peak selling weeks.
- **10. Expected technical or SEO benefit:** One dated, consistent Ramadan offer instead of two pages that disagree with the rest of the site.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed; 1 confirmed, relabelled (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: the defects in the offer, the conflicting booking advice on the Ramadan pages, and the competitor view that no rival publishes an instalment plan. The opportunity is not accepted until the owner has confirmed the real terms; promote it only after the page is correct.
- **Merged from:** A01-04 (Business Strategy & Model): Ramadan instalment offer: instalments run past the trip, three hotel classes share one price, the enrolment form does not exist; A08-14 (On-page SEO & Keyword Strategy): Ramadan pages disagree on when to book, and the installment offer shows one price for 3-, 4- and 5-star hotels; A19-05 (Competitor & Market Intelligence): No rival agency of the ten publishes a monthly instalment plan: MavensFLY's could be its most distinctive offer once the terms are confirmed

### M-036 — Umrah and Ramadan package pages name no hotel, distance, room-type price or date; 5 of 9 rival Umrah sellers show all of these

- **1. Issue:** Umrah and Ramadan package pages name no hotel, distance, room-type price or date; 5 of 9 rival Umrah sellers show all of these
- **2. Affected page or component:** /package/umrah-economy-15, /package/umrah-executive-10, /package/umrah-vip-7 and the cards on /umrah-packages
- **3. Responsible specialist:** Competitor & Market Intelligence (Agent 19); On-page SEO & Keyword Strategy (Agent 08); Answer Engine Optimization (Agent 09)
- **4. Actual evidence:** All three package files carry the sentence 'No hotel name is promised on this page.' and give one quad-sharing 'from' price. Compared on 2 Dec 2026 with the 9 rival sites that sell Umrah: 5 name the hotel on the package (Trips.pk, Sastaticket, Muhammad Travels 'or similar', Hisar Travel, Pak Tours; a sixth, Travels Scope, lists hotels but not per package), 5 state the distance to the Haram, 5 price by room type (quad, triple, double), 2 publish dated departures (Hisar, D'Travel) and 2 say when prices were last checked (Trips.pk 'updated on 02-Dec-2026', Muhammad Travels 'checked October 2026'). Displayed prices for about 15 days economy from Lahore with flights: D'Travel PKR 260,000, Muhammad Travels 270,000-280,000, MavensFLY 285,000, Pak Tours 285,000 (14 days), Trips.pk 295,000 - so MavensFLY is mid-market on price. At the top end MavensFLY VIP (8 days, PKR 695,000) is the highest price in the survey, 23% above the next highest (Hisar 9 days, two named 5-star hotels 150 m from the mosques, half-board, PKR 563,815), with nothing named to explain it. The VIP page also says 'no sharing' two lines above 'quad-sharing basis', and the package pages list meals as not included while /umrah-cost-from-pakistan says breakfast, half-board and board are included (the contradiction itself is colleague issue A01-14; double and triple prices are A01-19; A08-17 notes the same gap from the search side). Rival figures are what each public page displayed on 2 Dec 2026 (pages saved in the scratch folder agents/19/pages, fetch list in notes/fetch-log.txt); none was confirmed by enquiry. Correction from the independent re-check: Replace 'MavensFLY VIP (8 days, PKR 695,000) is the highest price in the survey, 23% above the next highest (Hisar ...)' with: 'Among 7-9 day quad-sharing packages MavensFLY VIP (8 days, PKR 695,000) is the highest displayed price: 23% above Hisar's 9-day package with two named 5-star hotels 150 m from the mosques (PKR 563,815), and about 70-76% above the 7-day 5-star quad prices shown by Trips.pk (PKR 407,850) and Muhammad Travels (PKR 395,000, hotel 0-100 m). Longer rival packages cost more (Trips.pk 5-star up to PKR 801,500; Muhammad Travels 15-day 5-star double PKR 665,000).' Add: 'MavensFLY Executive (10 days, PKR 425,000, no hotel class named) sits 21% above Trips.pk's displayed 10-day 4-star quad price (PKR 349,850) and just under its 10-day 5-star (PKR 435,850).' Replace 'Pak Tours 285,000 (14 days)' with 'Pak Tours 285,000 (14 days, its Standard package with a 4-star hotel shown as 50 m from the Haram - a higher class than MavensFLY Economy at the same price)'.
  - `site:package/umrah-economy-15/index.html:160` — "No hotel name is promised on this page."
  - `site:package/umrah-vip-7/index.html:162` — "no rushing, no sharing."
- **5. Current condition:** A buyer comparing MavensFLY with a rival sees a price on both sites, but only the rival tells him which hotel, how far it is from the Haram, how many share the room and when the group leaves. On the VIP page he also reads two statements that cannot both be true.
- **6. Why it is a problem:** The price is not the problem; the missing detail is. Every advice page that appeared in the searches (Wego, ilmkidunya, Trips.pk, Basma's blog) tells buyers to get hotel names, room type and nights in writing before paying. A page that says no hotel is promised reads as the weaker offer even when the price is fair, and the highest VIP price in the market with nothing named is very hard to defend. Correction from the independent re-check: Replace 'the highest VIP price in the market with nothing named' with 'the highest price displayed for a trip of about a week, with nothing named'.
- **7. Recommended solution:** For each tier publish: the usual hotel in Makkah and in Madinah as 'X or similar', the distance in metres or minutes, nights in each city, the meal plan, the price for quad, triple and double, and 'prices checked <month year>'. Settle the wording on meals and on VIP sharing so every page agrees. The owner supplies the facts (questions 3 to 7). Do not publish a hotel name the business cannot actually deliver.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Removes the main reason a price-comparing family would pick Muhammad Travels, Hisar or Trips.pk over MavensFLY at a similar price, and gives the VIP price a reason.
- **10. Expected technical or SEO benefit:** Named hotels, room-type offers and a price date can be added to the Product data the package pages already carry, which no Lahore-sized rival except Muhammad Travels has.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections; 1 confirmed; 1 not yet re-checked (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: the same missing detail on the three package pages and the Ramadan page, and the same remedy. What is verified is the absence and the comparison; the remedy needs real facts from the owner and nothing may be invented or promised that the business cannot honour. The search observation behind one report came from a US-based tool and is treated as supporting colour only. The answers specialist adds that the comparison a buyer most needs, hotel distance bands for Economy, Executive and VIP, exists only in hidden data on /umrah-packages, where it also calls VIP 'five-star, Haram-view', which the VIP page declines to promise (M-050). One visible table once the owner confirms each band; until then the unconfirmed hidden figures should not stand either (M-121).
- **Merged from:** A19-01 (Competitor & Market Intelligence): Umrah package pages name no hotel, distance, room-type price or date; 5 of 9 rival Umrah sellers show all of these; A19-04 (Competitor & Market Intelligence): Ramadan 2027 page gives price ranges per ten-day slot with no trip length in nights, hotel class or room type; two rivals publish all three with a price; A08-17 (On-page SEO & Keyword Strategy): Pages that win Umrah searches show details MavensFLY pages lack: prices by duration and hotel class, named hotels, a licence number; A09-06 (Answer Engine Optimization): The Economy / Executive / VIP comparison exists only in hidden data; no page shows the three tiers side by side

### M-158 — Campaign pages built in the staff console (/promo/<name>) show 'Page not found' on the public site, though the console calls them live

- **1. Issue:** Campaign pages built in the staff console (/promo/<name>) show 'Page not found' on the public site, though the console calls them live
- **2. Affected page or component:** Staff console > Marketing Pages; every https://mavensflytravel.com/promo/<slug> address; the campaign lead form (hotelRequests) and its page-view counter
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** The console's Marketing Pages screen tells staff 'Ads land on /promo/<slug>' and its 'Preview / open live page' button opens https://mavensflytravel.com/promo/<slug> (admin_marketing.dart lines 124 and 329). That page type exists only in the old Flutter app (app_router.dart line 119). The static site that now answers on mavensflytravel.com has no /promo folder and its nginx config says the /promo hub was removed. Read-only checks on 3 December 2026: curl https://mavensflytravel.com/promo/saudi-promo-tickets -> 404, https://mavensflytravel.com/promo/test-slug -> 404, local copy http://127.0.0.1:8188/promo/test-slug -> 404; https://admin.mavensflytravel.com/promo/test-slug -> 200 (the Flutter app, 29,767 bytes). /promo/saudi-promo-tickets is a real old address: the Flutter router sent /saudi-airline-promo-2026 to it (app_router.dart line 278). Not known: how many campaign pages are published in the database, and whether any advert, QR code or shared link still points at a /promo address. I did not look at any ad account.
  - `console:lib/features/admin/admin_marketing.dart:124` — "'Ads land on /promo/<slug>; leads carry the campaign and '"
  - `console:lib/features/admin/admin_marketing.dart:329` — "'https://mavensflytravel.com/promo/${p.slug}'),"
- **5. Current condition:** Staff can still build and publish a campaign landing page in the console, and the console still says ads land on mavensflytravel.com/promo/<name>. Since the public site became static HTML that address shows 'Page not found'. The campaign page, its lead form and its view counter now work only on the admin address and the two old Firebase addresses.
- **6. Why it is a problem:** Any advert, QR code or message that sends people to a /promo address lands on an error page, so that click is paid for and lost. Staff have no warning: the console shows the page as published. The fix proposed for the old copies of the site (A05-12) would also remove the last place these pages still open.
- **7. Recommended solution:** Do not change any advert. First the owner lists which campaign pages are published and where their links are used. Then choose one: (a) rebuild the campaign page as a static template on the public site that writes the same lead record, or (b) as a stop-gap, have the public site's nginx forward /promo/<slug> (keeping the tracking tags) to the host that still renders it, or (c) if campaigns are no longer used, hide the Marketing Pages screen. Until one is done, put a plain warning on that console screen and keep /promo/ out of the redirect in A05-12.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Paid and shared campaign links reach a working page again, and staff stop publishing pages nobody can open.
- **10. Expected technical or SEO benefit:** One known home for campaign pages; the old Flutter storefront can then be retired without breaking them.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the architecture skeptic and checked read-only on 3 December. Kept separate from the dead editors (M-033) and the lost redirects (M-061): here a whole page type is missing, and an advert or QR code pointing at one lands on an error page. How many campaign pages are published, and where their links are used, is not known, so it is ruled High, not Critical; the owner lists them first and no advert is changed meanwhile. The clean-up of the old copies (M-100) must leave /promo/ working until this is decided.
- **Source:** A05-91

### M-159 — Umrah visa pages contradict themselves: the mahram question is answered both ways, three visa lengths are unexplained and no rule is dated

- **1. Issue:** Umrah visa pages contradict themselves: the mahram question is answered both ways, three visa lengths are unexplained and no rule is dated
- **2. Affected page or component:** /umrah-visa-assistance, /visas/saudi-arabia-umrah, /apply-visa/saudi-arabia-umrah, /faqs, /destinations/taif against /guides/umrah-for-women and /guides/umrah-visa-requirements-pakistan
- **3. Responsible specialist:** Answer Engine Optimization (Agent 09); Content Strategy & Copywriting (Agent 14); Business Strategy & Model (Agent 01); Competitor & Market Intelligence (Agent 19)
- **4. Actual evidence:** grep for 'mahram' across the site. /umrah-visa-assistance line 162 asks 'Do women under 45 need a mahram for Umrah from Pakistan?' and answers 'For women under 45: mahram details per current policy.' That is neither yes nor no. The same phrase is in the document lists on /visas/saudi-arabia-umrah (line 158), /apply-visa/saudi-arabia-umrah, /faqs (line 152) and /destinations/taif, which implies a mahram document is needed. /guides/umrah-visa-requirements-pakistan line 141 says 'Women no longer require a mahram under current Saudi rules' and /guides/umrah-for-women line 141 says 'Saudi rules were changed to allow women to perform Umrah without a mahram'. A web search on 3 Dec 2026 ('can women perform Umrah without mahram from Pakistan') returned Arab News reporting that Saudi Arabia allowed women to perform Umrah and Hajj without a mahram in October 2022; I did not verify the current rule with a Saudi or Pakistani official source. The same pages also give three different document lists: the guide lists hotel and return-flight bookings and no CNIC; the visa pages list a CNIC and no bookings; /ramadan-offer says 'Only your CNIC and passport for now'.
  - `site:umrah-visa-assistance/index.html:162` — "<summary>Do women under 45 need a mahram for Umrah from Pakistan?</summary><p>For women under 45: mahram details per current policy."
  - `site:visas/saudi-arabia-umrah/index.html:158` — "For women under 45: mahram details per current policy"
- **5. Current condition:** A woman, or the family booking for her, gets a non-answer on the page where she applies and a clear 'not required' in the guides. An answer engine reading the site can quote either.
- **6. Why it is a problem:** This is one of the most asked Umrah questions in Pakistan and it decides whether a family books. A site that answers it both ways looks unsure of the rules, and the wrong version repeated by an assistant in the company's name is a real risk.
- **7. Recommended solution:** The owner states the rule the office applies today and the date it was last checked. Write one answer that starts with yes or no, in 40 to 60 words, and use the same words on the visa page, the application page, the FAQ page and both guides. Remove 'For women under 45: mahram details per current policy' from the document lists, or replace it with the exact document that is really asked for. Do the same for the documents list: one list, one wording, everywhere.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** Women travellers and their families get a straight answer and a reason to trust the office that gave it.
- **10. Expected technical or SEO benefit:** One consistent, quotable answer across seven pages instead of two conflicting ones.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 2 not yet re-checked; 2 added by the skeptic; 1 confirmed with corrections (of 5 specialist findings merged here)
- **Chief Auditor's ruling:** Four reports (two from the answers specialist, one from content, one added by the business skeptic) of one gap: the Umrah visa facts on the site were never confirmed by the person who files the visas. Verified: the mahram question is answered both ways, and 14-, 30- and 90-day visas are sold beside 'stay up to 90 days' with no explanation. Not verified: what the rules are today (validity before entry, vaccination proof, the hotel booking a visa may now require). The public reports cited are not official sources, so nothing is rewritten until the owner confirms each rule and its date; then one wording is used on every page. The five competing Umrah visa pages are M-066. Also merged here (3 December): the skeptic's added issue A19-91, that the Umrah visa page gives three fees without saying what each covers while two rivals state theirs; it is the same page and the same decision for the owner.
- **Merged from:** A09-02 (Answer Engine Optimization): 'Do women under 45 need a mahram for Umrah?' is asked on the visa page and not answered; two guides say the opposite; A09-08 (Answer Engine Optimization): Umrah visa, health and season rules are stated as current with no date or source; public reports suggest some have changed; A14-06 (Content Strategy & Copywriting): Umrah visa is sold as '14-day', '30-day' and '90-day' at three prices while the same pages say the visa allows a stay of up to 90 days; A01-91 (Business Strategy & Model): Umrah 'visa only' is sold for a flat fee with no mention of the hotel booking the site's own guide says must come first; A19-91 (Competitor & Market Intelligence): Umrah visa only: MavensFLY shows from PKR 32,000, two rivals show PKR 45,000-65,000 and say what it covers; MavensFLY's page does not

### M-160 — UK visa page quotes a government fee of GBP 115; gov.uk lists GBP 135 (6 months) and GBP 506 (2 years)

- **1. Issue:** UK visa page quotes a government fee of GBP 115; gov.uk lists GBP 135 (6 months) and GBP 506 (2 years)
- **2. Affected page or component:** /visas/united-kingdom, /apply-visa/united-kingdom, /destinations/london; the same undated habit on /visas/united-states, /visas/canada and /visas/schengen (not /hajj-packages, which dates its figures)
- **3. Responsible specialist:** Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Read https://www.gov.uk/standard-visitor/apply-standard-visitor-visa on 3 December 2026: Standard Visitor visa GBP 135 for 6 months, GBP 506 for the 2-year visa. The MavensFLY page says 'Visa fee approx GBP 115 (~PKR 40,000)' and sells the total at PKR 55,000 (6 months) and PKR 195,000 (2 years). At the page's own exchange rate (40,000 / 115 = about PKR 348 to the pound) the government fee alone is now about PKR 47,000 and about PKR 176,000, before the visa-centre fee and MavensFLY's own charge; both published totals are still above those figures. The same sentence is on the London destination page, and the application form offers '6 months — PKR 55,000'. The US (USD 185), Canada (CAD 100 + CAD 85) and Schengen (EUR 90) fees carry no date and were not checked. The Hajj page does date its figures ('announced on 29 July 2026', 'as announced by the Ministry of Religious Affairs in August 2026').
  - `site:visas/united-kingdom/index.html:156` — "Visa fee approx GBP 115 (~PKR 40,000) plus VFS &amp; service fee; total PKR 55,000 (6 months) / PKR 195,000 (2 years, multiple entry)"
  - `site:destinations/london/index.html:161` — "Visa fee approx GBP 115 (~PKR 40,000) plus VFS &amp; service fee"
- **5. Current condition:** The UK visa page states a government fee that is GBP 20 below today's official fee, and publishes all-in prices built on it. No fee copied from a government or embassy says when it was last checked.
- **6. Why it is a problem:** A customer who checks gov.uk sees a different number in one minute, which weakens trust in the other prices on the site. Whether the published totals still leave the intended margin is for the owner to say.
- **7. Recommended solution:** 1) Owner re-checks the UK price; replace 'GBP 115' with the current fee and the words 'UK government fee, checked on <date>'. 2) Check the US, Canada and Schengen government fees against their official pages and add the same 'checked on' line. 3) Rule for the house style sheet: any figure that belongs to someone else (embassy, ministry, airline) names its source and the date it was checked, and is re-checked each month. The Hajj page already says when the Ministry announced its figures; no change needed there.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** No customer catches the site out on a price they can check themselves. Whether PKR 55,000 and PKR 195,000 still leave the intended margin is for the owner to say: at the page's own rate both are still above the government fee.
- **10. Expected technical or SEO benefit:** One dated source line per third-party figure makes monthly price checks a ten-minute job.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single report. The Chief Auditor re-read gov.uk on 3 December 2026: the Standard Visitor visa is GBP 135 for six months and GBP 506 for two years, as the specialist says; the page here says GBP 115. Ruled High: the published all-in price of PKR 55,000 is built on a fee that is GBP 20 too low, so the office either absorbs the difference or raises the price after quoting. Only the UK fee was compared with its official source; the US, Canada and Schengen figures are unchecked, not known to be wrong. Kept separate from the two-price pages (M-048): a different cause. The new price is the owner's to set.
- **Source:** A14-01

### M-182 — Visa application forms and the sign-in page refuse an email address with a dot before the @, such as first.last@gmail.com

- **1. Issue:** Visa application forms and the sign-in page refuse an email address with a dot before the @, such as first.last@gmail.com
- **2. Affected page or component:** All 19 /apply-visa/<country> pages (step 1) and /account
- **3. Responsible specialist:** Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Not from the re-check of this specialist: found on 3 December 2026 by the independent forms reviewer of release 1 (script review/forms/t13_email.cjs in the scratch folder, same result on today's site and on the release), then reproduced by the Chief Auditor with tool/enterprise_audit/tests/email_field.cjs at 390 px on a local copy that carries today's script: on /apply-visa/uae and /apply-visa/saudi-arabia-umrah the addresses first.last@gmail.com and m.a.khan99@yahoo.com show 'Enter a valid email' and step 2 does not open; on /account first.last@gmail.com is answered 'That email address doesn't look right.' Addresses with no dot before the @ pass. Cause: the check compares the position of the FIRST dot in the address with the position of the @.
  - `site:assets/js/group-e.js:246` — "if(em&&!(em.indexOf('@')>0&&em.indexOf('.')>em.indexOf('@'))){ geShowErr('eAvEmail',true); ok=false; } else geShowErr('eAvEmail',false);"
  - `site:assets/js/group-e.js:305` — "if(!(em.indexOf('@')>0&&em.indexOf('.')>em.indexOf('@'))){"
- **5. Current condition:** A customer whose email address has a dot in the name part cannot pass step 1 of a visa application unless they delete the address. The field is optional, so some customers get through by leaving it empty; the form tells the others that their real address is not valid.
- **6. Why it is a problem:** Addresses of the form first.last@ are common. A customer who is told their own address is invalid either gives up on the application or removes the email, and staff lose a second way to reach them. Nothing tells staff this is happening, so the loss is invisible.
- **7. Recommended solution:** Compare the position of the LAST dot with the @ (lastIndexOf in place of indexOf) on both lines of assets/js/group-e.js. Done and tested on branch claude/fix-email-lceb3b of the site repository: 24 cases on two visa forms and the account page; ordinary addresses are accepted and text that is not an email address ('abc', 'a@b', 'name@gmail') is still refused. Bump the release version when it goes live so browsers fetch the corrected script.
- **8. Priority:** High — Verified problem
- **9. Expected business benefit:** No visa applicant is turned away at the first step because of how their email address is written.
- **10. Expected technical or SEO benefit:** One validation rule that matches how email addresses are actually written; covered by a browser test.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 3)
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Found by the independent forms reviewer of release 1 and reproduced by the Chief Auditor in a browser (5 of 24 cases fail on today's code, none with the repair). A one-word repair that changes nothing a visitor sees. It waits for the owner's yes only because it was not among the items the owner answered on 3 December.
- **Source:** AQC-95

## Medium priority (95)

### M-007 — Files of the wrong kind get a green tick, then are thrown away or saved empty when the booking is sent

- **1. Issue:** Files of the wrong kind get a green tick, then are thrown away or saved empty when the booking is sent
- **2. Affected page or component:** /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7 and all 19 /apply-visa/<country> pages (document and receipt uploads)
- **3. Responsible specialist:** Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Local copy http://127.0.0.1:8188, 390 px and 1440 px, scripts t06_booking.cjs, t07_booking_sim.cjs, t09_visa.cjs, t13_sim2.cjs in the QC scratch folder. 1) Choosing a file: a Word file (.docx), a text file (.txt), a program (.exe), an iPhone-format photo (.heic) and an empty 0-byte .jpg were each shown as accepted, e.g. '✓ wrong-type-program.exe (30 KB)', '✓ iphone-photo.heic (200 KB)', '✓ empty-zero-bytes.jpg (0 KB)'. Only size is checked at this point (main.js line 241; group-e.js line 9). 2) Saved path, simulated with the site's own test hook (mf-firebase.js line 40; nothing left the browser): with .exe, .heic and .docx as the three documents and a good receipt, the booking record was written but 0 of 3 document records were (1 write instead of 4), and the screen still said 'Booking received!' and 'Your payment and documents are with our verification team'. The cause is mf-booking.js line 163 and mf-visa.js line 148: a document that fails the type check is dropped with no message. 3) A wrong-kind RECEIPT on the booking form: the page jumped back to the top of step 3; the message 'Could not submit — please try WhatsApp.' was 3,118 px down the page with the screen at 29 px (phone) and 2,737 px down (desktop), so nothing visible changed (screenshot shots/t07-mobile-book-wrong-type-receipt-after-submit-viewport.png). The useful message that exists in the code, 'Please choose a photo (PNG/JPG/WebP) or a PDF.' (mf-config.js line 144), is never shown. 4) A wrong-kind receipt on /apply-visa/uae: the result screen kept 'Application received!', reference MF-REQ-261202-9169, three green ticks and 'Track this application', with one grey line reading 'Could not submit — please try WhatsApp.' (screenshot shots/t09-mobile-applyvisa-wrong-type-receipt-result.png). 5) The empty 0-byte receipt was saved as an empty receipt ('data:image/jpeg;base64,' and nothing after it) on a booking marked 'paymentReview' (out/t13_sim2.json). The visa pages invite the problem: their upload boxes accept every image type (accept="image/*,.pdf"), while the save step allows only PNG, JPG, WebP and PDF. Not measured: what a real iPhone hands over from its photo library (it often converts to JPG; from the Files app it does not).
  - `site:assets/js/mf-booking.js:163` — "}).catch(function () { return null; });"
  - `site:assets/js/mf-config.js:144` — "reject({ code: 'mf-file-type', message: 'Please choose a photo (PNG/JPG/WebP) or a PDF.' });"
- **5. Current condition:** A customer who picks the wrong kind of file sees a green tick. If it is a document, the booking is saved without it and the customer is told the documents arrived. If it is the bank receipt, the booking form silently returns to the top of the payment step, and the visa form shows 'Application received!' with a reference next to 'Could not submit'.
- **6. Why it is a problem:** Staff open a booking marked 'payment under review' and find no passport, no CNIC or an empty receipt, while the customer believes everything was sent. That is a phone call to chase papers on every such booking, and an argument about whether the receipt was sent. The customer with the wrong receipt taps Submit again and again with no visible answer, or leaves with a reference number that was never saved.
- **7. Recommended solution:** 1) Check the file when it is chosen, with the same list the save step uses (mf-config.js lines 49-50): refuse a wrong kind or an empty file there and show the message that already exists, 'Please choose a photo (PNG/JPG/WebP) or a PDF.', under that upload box. No tick for a refused file. 2) Make the visa upload boxes ask for the same types as the booking boxes (.png,.jpg,.jpeg,.webp,.pdf). 3) At save time never drop a document silently: if one fails, save a note on the booking ('CNIC not received') and tell the customer which one to send on WhatsApp. 4) Show any submit error next to the Submit button and scroll to it; on the visa form go back to the payment step instead of showing 'Application received!'. 5) If the owner wants iPhone HEIC photos accepted, the shrink-in-the-browser step proposed in A03-08 and A15-08 also converts them to JPG, which removes this case.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Every saved booking arrives with the papers the customer thinks they sent, or with a clear note of what is missing. No dead Submit button at the payment step.
- **10. Expected technical or SEO benefit:** One validation rule shared by the picker and the save step; no swallowed upload errors; no empty receipt strings in the bookings collection.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Partly fixed, live since 3 December 2026 (release 1, approval pack A6): after a save the customer is told which documents were not attached, and a wrong kind of receipt is refused with the reason; a wrong kind of file still gets a tick when it is chosen
- **Independent re-check:** 1 confirmed, relabelled (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Kept separate from the 600 KB limit (M-006): different cause (the file type is not checked when chosen) and a different fix. Lowered from High to Medium by the skeptic, who reproduced every part: how often a customer picks a refused file type was not measured, the three booking pages already filter the picker, and the 19 visa forms have no link to them today. Check the type at the moment of choosing first; test on a real iPhone and Android phone before narrowing the visa boxes.
- **Source:** AQC-01

### M-008 — The website accepts PDF receipts and documents, but the staff console can only open pictures

- **1. Issue:** The website accepts PDF receipts and documents, but the staff console can only open pictures
- **2. Affected page or component:** /book/* and /apply-visa/* upload boxes; lib/features/admin/admin_leads.dart (receipt button and Documents list)
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** The upload boxes invite PDFs: book/umrah-economy-15/index.html line 200 accept=".png,.jpg,.jpeg,.webp,.pdf", and mf-config.js lines 49-50 accept application/pdf. On the local copy a booking with a PDF receipt went through to 'Booking received!' (failure_test.cjs, scenario S5). In the console the receipt is only ever read in admin_leads.dart: the 'Receipt' button (lines 1234-1246) passes the file straight to Image.memory, which can draw PNG, JPG and WebP but not a PDF. In the Documents list (lines 1557-1586) a file that is not an image gets a PDF icon and no tap action ('onTap: isImage ? … : null'). I searched lib/features/admin for every use of receiptUrl: lines 1079-1243 of that file are the only place it is shown. The other document viewer, booking_documents_panel.dart, says in its own comment that 'a PDF is offered as a card' (lines 278-280), and the card is an icon with a Close button (lines 318-327). Read from code; I did not sign in to the console to watch it fail.
  - `site:book/umrah-economy-15/index.html:200` — "accept=".png,.jpg,.jpeg,.webp,.pdf""
  - `console:lib/features/admin/admin_leads.dart:1243` — "child: Image.memory(base64Decode(receipt"
- **5. Current condition:** A customer who uploads the PDF receipt their banking app produced, or a scanned PDF passport, is told it was received. Staff see a Receipt button that cannot draw it and a document row that does nothing when tapped.
- **6. Why it is a problem:** Payment is by bank transfer and the receipt is the proof. When a customer uploads a PDF, staff cannot open it and have to ask for it again on WhatsApp, which looks careless and delays the booking. How many customers upload PDFs is not known; the form invites them.
- **7. Recommended solution:** In admin_leads.dart: if the stored file starts with 'data:application/pdf', offer 'Open PDF' (open it in a new browser tab or download it); keep Image.memory for pictures only, and show a clear 'cannot preview, download' message for anything else. The console's second viewer (booking_documents_panel.dart) has the same gap. The console already saves its own PDFs to the staff member's device (quotations, vouchers), so a download helper exists; use it in both viewers. Until that ships, the quickest safe stop-gap is to remove .pdf from the upload boxes and from mf-config.js and say 'photo or screenshot' (owner's choice). Moving files out of database records (A05-08) is the long-term fix.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Staff can see every receipt and document a customer sends; no second request for proof of payment.
- **10. Expected technical or SEO benefit:** File type is handled explicitly in the lead panel instead of assuming every upload is an image.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed, relabelled (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single report, read from the code of both sides. A fix in the staff console only; nothing a customer sees changes. Lowered from High to Medium by the skeptic: the code facts hold, but the file is stored, not lost, and the cost is one WhatsApp follow-up for a customer who uploads a PDF. How many do is not known.
- **Source:** A17-05

### M-009 — Error messages are broken on four forms: Contact, Track and the Umrah visa form show none; visa uploads show one before any file is chosen

- **1. Issue:** Error messages are broken on four forms: Contact, Track and the Umrah visa form show none; visa uploads show one before any file is chosen
- **2. Affected page or component:** /contact, /track, /visas/saudi-arabia-umrah and all 19 /apply-visa/<country> pages
- **3. Responsible specialist:** UI/UX (Agent 03); Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Local test at phone width (scratchpad/agents/03/t08_errors.cjs, logs/t08_errors.log). Contact: pressing 'Send on WhatsApp →' with empty fields — all three messages get the class 'err show' but stay display:none; nothing appears and WhatsApp does not open. Same result on desktop with Enter (logs/t10_keyboard.log). Umrah visa form, step 1 with the number '123': the message stays hidden and the form does not move. Track with an empty box: nothing happens at all (no message, no request). /apply-visa/uae step 2: 'This file is larger than 600 KB — please choose a smaller file.' is visible under all five upload boxes before any file is chosen; step 3 'Bank transfer now' shows 'Please attach your bank transfer receipt…' immediately. The Umrah visa form shows three such messages before any mistake. Cause: the only style rule for error text is limited to the booking wizard (.wstep), and two different show/hide methods are used. Screenshots: scratchpad/agents/03/shots/proof-09a-contact-empty-submit-shows-nothing.jpg, scratchpad/agents/03/shots/proof-09b-visa-form-errors-before-any-file-chosen.jpg.
  - `site:assets/css/site.css:361` — ".wstep .err{display:none;font-size:13.5px;font-weight:700;color:var(--err);margin-top:6px}"
  - `site:contact/index.html:152` — "<p class="err" id="eCName" style="display:none;font-size:13.5px;font-weight:700;color:var(--err);margin-top:6px">Please enter your name.</p>"
- **5. Current condition:** On the contact form a visitor who misses a field, or types a short phone number, presses the button and nothing happens. On the visa forms a visitor is told their file is too large before they have chosen one.
- **6. Why it is a problem:** A button that does nothing looks broken, and the visitor cannot tell what to fix. Error text shown in advance is confusing and reads like an accusation. Both lose enquiries on pages that exist to collect them.
- **7. Recommended solution:** Use one rule for error text everywhere: hidden until needed, shown in the existing red style, announced to screen readers (role="alert"), with focus moved to the first field that needs fixing. Remove the inline 'display:none' from the contact, track and Umrah visa messages. On Track, show 'Please enter your reference or WhatsApp number' when the box is empty.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Visitors are told what to fix and complete the form; the contact form no longer silently refuses people.
- **10. Expected technical or SEO benefit:** One validation and error-display helper instead of three; errors exposed to assistive technology.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Partly fixed, live since 4 December 2026 (release 4, design round 2 C6): on the visa application forms the lines 'larger than 600 KB' and 'Please attach your bank transfer receipt' now wait until they apply. The other missing error messages were not part of this change (the contact form still shows none for an invalid phone number or an empty field)
- **Independent re-check:** 2 confirmed, relabelled (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists found the same faulty error rule and rated it High and Medium. First ruled High; the skeptic reproduced it and lowered it to Medium, and that is adopted: only a visitor who presses with an empty or wrong field is affected, the contact page still offers Call and WhatsApp beside the form, and the visa forms are not linked from anywhere. The messages already exist on the pages; approval is asked because visitors will now see them.
- **Merged from:** A03-09 (UI/UX): Error messages are broken on four forms: Contact, Track and the Umrah visa form show nothing; visa forms show errors before any mistake; A15-11 (Conversion Rate Optimization): Buttons that seem dead: errors never show on the contact form, always show on visa uploads, and the planner's Continue is inert

### M-025 — On a phone, 152 of 167 pages show no enquiry button of their own on the first screen; on 68 the photo banner fills the whole screen

- **1. Issue:** On a phone, 152 of 167 pages show no enquiry button of their own on the first screen; on 68 the photo banner fills the whole screen
- **2. Affected page or component:** 12 city Umrah pages (first button 7.7 to 8.2 screens down), 20 visa country pages (2.7 to 4.9), 8 Umrah duration pages (3.1 to 4.0), 20 destination guides, 26 travel guides, /tours (8.4), /services (8.6), /hotels (5.5), /flights (4.4); /umrah-packages and /faqs have none
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15); Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Playwright on the local copy at 390x844, all 167 real pages (agents/15/t10_ctamap.cjs, results in ctamap.json): for each page I listed every visible WhatsApp link, phone link, booking link, /plan or /contact link and form button inside the page content, with its position. Only 5 pages have one on the first screen (/, /reviews, /account, /news, /track). The 10 package and tour pages have the sticky price bar. The other 152 have neither. The middle value for the first button is 2.75 screens down; 18 pages need 5 screens or more. /umrah-packages and /faqs have none in their content. The evidence pack agrees: in evidence/sweep.json the first phone screen of 146 of 168 pages contains only the eight header and bottom-bar items (phone number, logo, menu, Home, Packages, Enquire, Track, Contact). On /umrah-packages the HTML holds a 'Book now' button on each card, but main.js rebuilds the cards without it. Correction from the independent re-check: Middle value for the first in-content button is about 2.8 to 2.9 screens depending on what is counted (specialist 2.75, verifier 2.9). All 152 pages still show the bottom-bar Enquire button and the top-bar phone link on the first screen.
  - `evidence:SWEEP.md:322` — "- `/umrah-packages/lahore` — H1 "Umrah packages from Lahore." at y=248: "+92 325 7359610", "MavensFLY Travel & Tours — home", "Open menu", "Home", "Packages", "Enquire", "Track", "Contact""
  - `evidence:SWEEP.md:164` — "| `/umrah-packages/lahore` | 10 | 44 | 20 | 3 | 52 | 17% | yes | 0 | img /assets/kaaba-hero.jpg |"
- **5. Current condition:** A visitor who lands from Google on 'Umrah packages from Lahore' sees a photo, a headline and price chips. Without scrolling, the only ways to enquire are the small phone number at the very top and the round Enquire button, which opens the generic sheet. The page's own 'Get a quote on WhatsApp' button is eight screens down, on a page ten screens long.
- **6. Why it is a problem:** Whoever does not scroll that far is never asked. How many that is cannot be measured today, but the pages that search brings people to do not ask for the enquiry at the moment interest is highest.
- **7. Recommended solution:** Add one clear button under the headline of every landing template, for example 'WhatsApp for today's price', with a ready-made message that names the page (city, duration or visa country). Repeat it after the price table and at the end of the page. Put a 'Book' or WhatsApp button back on the package cards. This is a visible change: prepare before and after screenshots for approval.
- **8. Priority:** Medium — Recommendation
- **9. Expected business benefit:** Visitors can enquire about exactly what they are reading without hunting for a button.
- **10. Expected technical or SEO benefit:** One reusable hero button per template; page-specific WhatsApp messages make enquiries easier to sort.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 2 confirmed, relabelled (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged because the cause and the remedy are one: the banner carries the page's whole introduction, so no button fits; a shorter banner with one main button fixes both. Both specialists rated it High and called it verified. The skeptic confirmed the count (152 of 167 pages) but relabelled it, and that is adopted: every first screen already carries the round Enquire button and the phone link, nothing is broken, and the loss cannot be measured today, so this is a Medium recommendation. The banner measurement (68 pages) has not yet been re-checked. The home page's own first screen is M-026; the lost 'Book now' is M-047.
- **Merged from:** A15-06 (Conversion Rate Optimization): On a phone, 152 of 167 pages have no page-specific enquiry button on the first screen; the page's own button is about 3 screens down; A04-04 (Creative Director & Visual Design): On phones the photo-and-text banner fills the whole first screen on 68 of 167 pages; on desktop its lines run to 144 characters

### M-037 — Hotel, flight, group-ticket and transport forms reject a number typed as +92... and every overseas number

- **1. Issue:** Hotel, flight, group-ticket and transport forms reject a number typed as +92... and every overseas number
- **2. Affected page or component:** /hotels, /flights, /group-tickets, /transport (strict rule); /book, /apply-visa, /contact (any 10 digits); /plan (any 7 digits)
- **3. Responsible specialist:** UI/UX (Agent 03); Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Local test (scratchpad/agents/03/t07_forms.cjs, logs/t07_forms.log) on /hotels and /flights: '03001234567', '0300 1234567' and '0300-1234567' are accepted; '+92 300 1234567', '923001234567', '00923001234567', '3001234567' and '+44 7911 123456' all give 'Please enter a valid WhatsApp number (03xx xxxxxxx).' The booking form accepts '0000000000' and 'hello 1234567890 world' (logs/t02_umrah.log). The site prints its own number as '+92 325 7359610', and the trip planner offers 'United Kingdom', 'USA / Canada' and 'Gulf' as departure points. Screenshot: scratchpad/agents/03/shots/proof-16-plus92-number-rejected-on-hotel-form.jpg.
  - `site:assets/js/group-c.js:4` — "function gcValidPK(v){ return /^03\d{2}[- ]?\d{7}$/.test(v.replace(/\s+/g,' ').trim()); }"
  - `site:assets/js/main.js:236` — "function validPK(v){ var d=String(v||'').replace(/[^0-9]/g,''); return d.length>=10; }"
- **5. Current condition:** A visitor who types their number the way you print yours (+92 …) is told it is invalid on four service forms. An overseas Pakistani cannot use those forms at all.
- **6. Why it is a problem:** Overseas relatives often arrange and pay for Umrah and hotel bookings. Refusing their number refuses their business. Inconsistent rules also let nonsense numbers through elsewhere.
- **7. Recommended solution:** Use one shared acceptance rule on every form: 03xx xxxxxxx, +92 / 92 / 0092 followed by 3xx xxxxxxx, and any international number of 8 to 15 digits that starts with +. Show one example under the field. Do not change the format in which numbers are saved until the staff console and the tracker (which looks bookings up by phone number) are checked against the same rule.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Nobody is turned away for typing a correct number; staff receive numbers in one format.
- **10. Expected technical or SEO benefit:** One validation function instead of three.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 3, small repairs)
- **Independent re-check:** 1 confirmed with corrections; 1 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists, same test, same result. One phone rule for every form; the impossible values the booking form accepts are M-038.
- **Merged from:** A03-16 (UI/UX): Hotel, flight, group-ticket and transport forms reject +92 and overseas numbers; three different phone rules are used across the site; A15-13 (Conversion Rate Optimization): Hotel, flight, group and transport forms reject a number typed as +92… and every overseas number

### M-038 — Booking, visa and enquiry forms accept values that cannot be right: 1.5 travellers, phone 0000000000, travel dates in the past

- **1. Issue:** Booking, visa and enquiry forms accept values that cannot be right: 1.5 travellers, phone 0000000000, travel dates in the past
- **2. Affected page or component:** Step 1 of the booking form (3 /book pages) and of the visa application form (19 /apply-visa pages)
- **3. Responsible specialist:** Chief Auditor QC: functional flow testing (Agent QC); UI/UX (Agent 03)
- **4. Actual evidence:** Local copy, 14 input sets on the booking form and 10 on the visa form, at both widths (t06_booking.cjs, t09_visa.cjs; out/t06_booking.json, out/t09_visa.json), and one simulated save (out/t13_sim2.json). Booking form: travellers '1.5' was accepted and priced as 1; '1000' was accepted and the summary showed 'Total payable PKR 285,000,000'; WhatsApp number '0000000000' and '1234567890' were accepted; '03001234567 call after 6pm' was accepted whole; email 'not-an-email' and 'a@b' were accepted. The rule is only 'at least 10 digits somewhere in the text' (main.js line 236). In the simulated save the record held customerName '0000000000', phone '0000000000', email 'not-an-email', travelers 1. Visa form: travellers '0', '-3' and blank silently became 1, and '250' silently became 99 ('Total for 99 travelers: PKR 2,673,000'); no message in any case (group-e.js line 151). The visa form does check the email ('Enter a valid email'); the booking form does not. Correctly refused: an empty number and 'abc' on both forms, '12345' and '030012345' on the booking form. The visa form also accepted '0000000000'. A03-16 and A15-13 cover the separate, stricter rule on the hotel, flight, group and transport forms.
  - `site:assets/js/main.js:236` — "function validPK(v){ var d=String(v||'').replace(/[^0-9]/g,''); return d.length>=10; }"
  - `site:assets/js/main.js:254` — "function bkTravN(){ var n=parseInt($('bkTravN').value,10); return isNaN(n)?0:n; }"
- **5. Current condition:** The WhatsApp number is the only way to reach the customer (there is no name field; the number is also saved as the customer's name). Any text with ten digits in it passes. Traveller counts are not checked for whole numbers or a sensible upper limit, and the visa form changes the number without saying so.
- **6. Why it is a problem:** A booking with a number nobody can call is a lost customer who may already have paid. A mistyped number is far more common than a false one, and nothing helps the customer catch it. Text saved in the phone field also breaks 'track by phone number', which matches on the last nine digits. Junk bookings cost staff time.
- **7. Recommended solution:** Use one phone rule on every form (the same one A03-16 asks for): accept 03XXXXXXXXX, +92 / 92 / 0092 3XXXXXXXXX, and overseas numbers with a + and 8 to 15 digits; refuse letters and all-same-digit numbers; save digits only; show the number back on the result screen ('We will WhatsApp you on 0300 1234567'). Travellers: whole numbers only, 1 to a limit the owner sets (for example 50), with a message instead of a silent change. Booking email: the same check the visa form already has. These are messages on existing fields, no layout change.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Every saved booking has a number the team can actually message; fewer junk records; track-by-phone keeps working.
- **10. Expected technical or SEO benefit:** One shared validator; clean phone, traveller and email values in the bookings collection.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 added by the skeptic (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Kept separate from M-037: there the rule is too strict, here it is too loose, on different forms. The traveller limit is the owner's to set. The UI skeptic adds dates: the four service forms accept a travel date in 2021, and a tour booking accepts a return before its departure. Same cause (no sanity check on what is typed) and the same small fix, so it is merged.
- **Merged from:** AQC-05 (Chief Auditor QC: functional flow testing): Booking and visa forms accept and save values that cannot be right: 1.5 travellers, 1,000 travellers, phone 0000000000; A03-91 (UI/UX): Hotel, flight, transport and group-ticket forms accept travel dates in the past; a tour booking accepts a return before its departure

### M-039 — After every 'Continue' the booking and visa forms jump to the top of the page, leaving the next step one to two screens below

- **1. Issue:** After every 'Continue' the booking and visa forms jump to the top of the page, leaving the next step one to two screens below
- **2. Affected page or component:** /book/ (3 pages) and /apply-visa/ (19 pages)
- **3. Responsible specialist:** UI/UX (Agent 03); Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Local test (scratchpad/agents/03/t03_overflow.cjs, t02_umrah.cjs): after 'Continue' on step 1 the page is at scroll position 0 and the step card begins about 700 px down an 844 px screen; the photo header and title fill the view (scratchpad/agents/03/shots/proof-12-after-continue-page-is-back-at-top.jpg). The visitor scrolls past the same header three times in one booking. Step 3 of the booking is 2,833 px tall on a phone, 3.3 screens: four bank accounts with twelve 'Copy' rows sit between the payment choice and the receipt upload and 'Submit booking' button (logs/t02_umrah.log). On desktop step 3 is 2.5 screens (logs/t14_desktop.log). Correction from the independent re-check: Add: on /apply-visa/uae at 390×844 the page returns to scroll position 0 and step 2 begins at y=1580 (y=1606 at 360×800), nearly two screens down; the '700 px' figure applies to the booking form only.
  - `site:assets/js/main.js:289` — "window.scrollTo(0,0);"
  - `site:assets/js/group-e.js:168` — "window.scrollTo(0,0);"
- **5. Current condition:** Each step ends with the visitor looking at the page header again and having to find the form. The payment step is long enough that the Submit button is three screens below its heading.
- **6. Why it is a problem:** Every extra scroll in a form loses some people, and a form that 'disappears' after a tap makes less confident users think something went wrong.
- **7. Recommended solution:** After 'Continue', scroll to the step indicator (not the page top) and move focus to the new step's heading. Use a short header without the tall photo on form pages. On the payment step show one bank account by default with 'Show all accounts', so the receipt upload and Submit button stay close to the choice.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** A booking that feels like three short steps, as the page promises.
- **10. Expected technical or SEO benefit:** Correct focus management between steps; shorter step 3.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections; 1 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged. Accepted: scroll to the step, not the page top, which needs no approval. The shorter photo header one specialist adds is a design change and is not part of this fix.
- **Merged from:** A03-12 (UI/UX): After every 'Continue' the booking and visa forms jump to the page top; on a phone the next step is off-screen behind the photo header; A15-12 (Conversion Rate Optimization): After each step of the visa application the page jumps to the top; after Submit the confirmation is about two screens below

### M-040 — All 228 'Copy' buttons for the bank details on the 19 visa application pages do nothing

- **1. Issue:** All 228 'Copy' buttons for the bank details on the 19 visa application pages do nothing
- **2. Affected page or component:** All 19 /apply-visa/<country> pages, payment step ('Bank transfer now'): 12 Copy buttons per page
- **3. Responsible specialist:** Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Local copy, 390 px and 1440 px, scripts t09_visa.cjs and t14_copy.cjs (clipboard permission granted to the test browser). On /apply-visa/uae, /apply-visa/turkey and /apply-visa/oman, tapping 'Copy' beside the account number left the clipboard unchanged and the button still read 'Copy'. The same tap on /book/umrah-executive-10 and on /visas/saudi-arabia-umrah copied the account number and the button changed to 'Copied'. Cause: the visa application pages give the buttons the class 'copy' (12 on each of the 19 pages, counted with grep), and the only click handler on the site looks for 'copy-btn' (main.js line 317). No other script handles '.copy'.
  - `site:apply-visa/uae/index.html:206` — "<button type="button" class="copy" data-copy="
  - `site:assets/js/main.js:317` — "var b=e.target&&e.target.closest?e.target.closest('.copy-btn'):null;"
- **5. Current condition:** On the visa payment step each account title, account number and IBAN has a Copy button. Tapping it does nothing and gives no feedback.
- **6. Why it is a problem:** This is the moment the customer moves to their banking app. A dead Copy button means typing an account number of up to 14 digits or a 24-character IBAN by hand on a phone, which is slow and invites a mistyped transfer. A button that does nothing at the payment step also looks careless. These 19 pages have no links to them today (A15-10, A07-02), so few visitors hit this now; colleagues recommend linking them, and this should be fixed first.
- **7. Recommended solution:** One-line fix: make the handler in main.js match both names (closest('.copy-btn, .copy')), or rename the class in the 19 pages to 'copy-btn'. Then repeat test t14_copy.cjs: every button must put the value on the clipboard and show 'Copied'.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Customers paying a visa fee can paste the account number straight into their banking app; fewer mistyped transfers.
- **10. Expected technical or SEO benefit:** One copy handler covers every bank-details block on the site.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 3, button repairs)
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single report with a one-line fix and a repeatable test.
- **Source:** AQC-03

### M-041 — Choosing a tour in the booking form's Package list moves the visitor to an address that does not exist

- **1. Issue:** Choosing a tour in the booking form's Package list moves the visitor to an address that does not exist
- **2. Affected page or component:** Package list (#bkPkg) on /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7; the 7 addresses /book/<tour>
- **3. Responsible specialist:** Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Local copy, scripts t06_booking.cjs, t12_edge.cjs, t13_sim2.cjs. The Package list on each booking page offers 10 choices: 3 Umrah packages and 7 tours. Choosing 'Baku Tour' changed the address bar to /book/baku-tour (main.js line 424) while the page title and canonical link still said Economy Umrah. A plain request for each of the 7 tour addresses returned 404 (out/t12_edge.json, bookSelectTargets): baku-tour, 4-countries-tour, turkey-tour, dubai-tour, maldives-honeymoon, malaysia-tour, thailand-tour. Reloading the page showed 'Page not found.' and everything typed was gone (screenshot shots/t13-mobile-book-tour-after-reload-404.png). Meanwhile the form itself accepts the tour: in the simulated save a booking for 'Baku Tour', PKR 240,000, department 'tours', was written (out/t13_sim2.json). A05-15 mentions the 404 in passing and A05-23 proposes real tour booking pages; this issue is the defect as a visitor meets it.
  - `site:assets/js/main.js:424` — "history.replaceState(null,'','/book/'+id); fillBook(id);"
  - `site:book/umrah-economy-15/index.html:154` — "<select id="bkPkg"><option value="umrah-economy-15" selected>"
- **5. Current condition:** A visitor can switch the booking form to any of 7 tours. The form works and would save a tour booking, but the address now points to a missing page: refresh, 'share this page', a bookmark, or coming back from WhatsApp after the browser reloads the tab all give 'Page not found'.
- **6. Why it is a problem:** The form asks the visitor to leave the page (bank app, WhatsApp) and come back. On a phone the browser often reloads the tab on return, and the customer lands on an error page mid-booking. It is also an unplanned sales route: tours are sold by WhatsApp everywhere else on the site and have no dates (A01-18), yet here they can be 'booked' with a receipt.
- **7. Recommended solution:** Owner decides which: (a) tours are not booked online yet: remove the 7 tours from the Package list (safest, 10 minutes); or (b) tours may be booked online: create the 7 /book/<tour> pages as A05-23 proposes, and link them from the tour pages. In both cases stop changing the address to a page that is not there (main.js line 424) unless that page exists, and keep the title in step with the chosen package.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** No 'Page not found' in the middle of a booking; tours are either properly bookable or clearly not.
- **10. Expected technical or SEO benefit:** Every address the site puts in the address bar is a real page; removes 7 soft-broken URLs.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Partly fixed, live since 3 December 2026 (release 3, button repairs): the address no longer points at a missing page; whether tours can be booked online is the owner's decision
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The address no longer changes to a missing page on the fix branch. Still open, and the owner's choice: remove the 7 tours from the list, or allow tours to be booked online (M-151).
- **Source:** AQC-04

### M-042 — The phone's Back button leaves the booking form and does not close the Enquire panel or the menu

- **1. Issue:** The phone's Back button leaves the booking form and does not close the Enquire panel or the menu
- **2. Affected page or component:** /book/ and /apply-visa/ wizards; enquiry panel and menu on all pages
- **3. Responsible specialist:** UI/UX (Agent 03)
- **4. Actual evidence:** Local test (scratchpad/agents/03/t02_umrah.cjs, t14_desktop.cjs; logs/t02_umrah.log, logs/t14_desktop.log): pressing Back on step 3 of the booking went to /package/umrah-economy-15; Forward returned to step 1 (the phone number was kept by the browser, the step was not). Pressing Back with the enquiry panel open on /umrah-packages went to the home page; the same with the menu open. Steps and panels are not recorded in the browser history.
  - `site:assets/js/main.js:281` — "function showStep(n){"
  - `site:assets/js/main.js:13` — "function openSheet(el){"
- **5. Current condition:** On Android, Back is how people go 'one step back' or close a pop-up. Here it throws the visitor out of the booking or off the page.
- **6. Why it is a problem:** Losing a half-filled booking to one habitual gesture is an avoidable drop-off.
- **7. Recommended solution:** Record each wizard step and each open panel in the browser history so that Back returns to the previous step or closes the panel. Ask 'Leave this booking?' only when files have been attached.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Fewer bookings abandoned by accident.
- **10. Expected technical or SEO benefit:** Wizard state reflected in history; predictable Back/Forward.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed, relabelled (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single report; no visible change. Approval changed on the skeptic's ruling: the fix alters what the Back button does and adds a 'Leave this booking?' prompt, which a visitor notices.
- **Source:** A03-23

### M-043 — Booking form starts 1.9 screens down, a 'Download PDF brochure' button above it opens WhatsApp, and Back or a reload loses everything typed

- **1. Issue:** Booking form starts 1.9 screens down, a 'Download PDF brochure' button above it opens WhatsApp, and Back or a reload loses everything typed
- **2. Affected page or component:** /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Playwright on the local copy at 390x844 (agents/15/t03_book.cjs, t12_back.cjs): the first field is at 1,588 px (1.9 screens) and the first Continue button at 2,017 px, below the page banner and a package card. 'Download PDF brochure' is a WhatsApp link asking staff to send a brochure; no file downloads. On step 2 the phone's Back button left the form for the package page. A reload returned to step 1 with the number cleared. Choosing a tour in the Package list changed the address to /book/dubai-tour; reloading that address returned 404 'Page not found'.
  - `site:assets/js/main.js:267` — "Download PDF brochure</a></div></div>'"
  - `site:assets/js/main.js:266` — "please share the PDF brochure for the"
- **5. Current condition:** The visitor who tapped 'Enquire' must scroll nearly two screens before the first box. On the way there is a button that promises a download and instead opens WhatsApp, taking them out of the form. To pay by bank transfer they must leave for their banking app; if the browser reloads the page meanwhile, every answer and chosen file is gone.
- **6. Why it is a problem:** A long run-up, a misleading exit and lost progress each give a visitor who had decided to book a reason to stop.
- **7. Recommended solution:** Start the form directly under a short heading and move the package card below it or into the summary. Label the brochure button 'Ask for the brochure on WhatsApp'. Remember the answers in the browser until the booking is sent, and make the phone's Back button go back one step. Do not change the address to a /book/<tour> page that does not exist.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** More of the visitors who start a booking reach the end of it.
- **10. Expected technical or SEO benefit:** Form progress survives app switching, reloads and the Back button; no broken /book/<tour> addresses.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Kept separate from M-039: this is where the form sits on the page and what survives a reload, not the jump between steps.
- **Source:** A15-18

### M-044 — Payment step is 3.2 phone screens long: four bank accounts, then a 'send receipt on WhatsApp' note directly above a required upload box

- **1. Issue:** Payment step is 3.2 phone screens long: four bank accounts, then a 'send receipt on WhatsApp' note directly above a required upload box
- **2. Affected page or component:** Step 3 of /book/*; the 'Bank transfer now' choice on /apply-visa/*; /visas/saudi-arabia-umrah
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Playwright on the local copy at 390x844 (agents/15/t03_book.cjs): the payment step is 2,720 px tall (3.2 screens). It lists four accounts with 12 copy rows: two company accounts, then two under 'OWNER'S ACCOUNTS' in a personal name. A 'PAYMENT CONFIRMATION' block with a WhatsApp button sits above the required 'Attach payment receipt *' box (at 3,045 px); 'Submit booking' is at 3,351 px. On the visa form, choosing 'Bank transfer now' makes the payment step 3,586 px tall (4.2 screens; agents/15/t18_visa_receipt.cjs). /info/payment-methods speaks of one 'official company account'. In step 2, 'Send documents on WhatsApp instead' opens WhatsApp at once, in the middle of the form.
  - `site:assets/js/main.js:312` — "<p class="bank-group">OWNER’S ACCOUNTS</p>"
  - `site:assets/js/main.js:314` — "<b>PAYMENT CONFIRMATION</b><p>After completing the payment, kindly share the payment receipt along with the required documents"
- **5. Current condition:** To reach the Submit button the visitor scrolls past four accounts. Two are in an individual's name, which a careful customer may question when paying a company. A note tells them to send the receipt on WhatsApp just above a box that demands they upload it, so they get two different instructions.
- **6. Why it is a problem:** The step works, but it is long and sends mixed signals at the moment of payment. Some visitors will send the receipt on WhatsApp, think they are done and never press Submit.
- **7. Recommended solution:** Show the company accounts first and fold the others behind 'More accounts'. Put the receipt box and the Submit button straight after the first account. Change the WhatsApp note to 'Upload the receipt below — or send it on WhatsApp and tap Submit'. Make the documents button say that it opens WhatsApp. The owner decides which accounts customers should see.
- **8. Priority:** Medium — Recommendation
- **9. Expected business benefit:** A shorter, clearer payment step with one instruction and company accounts in front.
- **10. Expected technical or SEO benefit:** Fewer bookings left unsubmitted after the customer has paid.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** A recommendation, not a fault. Which accounts are shown is decided under M-051; the layout follows from that decision.
- **Source:** A15-17

### M-045 — Not confirmed that a new booking or visa reference can be found on the Track page, although the result screens send customers there

- **1. Issue:** Not confirmed that a new booking or visa reference can be found on the Track page, although the result screens send customers there
- **2. Affected page or component:** /track for references issued by /book/ and /apply-visa/
- **3. Responsible specialist:** UI/UX (Agent 03); Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** The public site's own tracking script records the link between bookings and tracking as unverified. This repository contains a server module written to close that gap, and its header says the gap was 'confirmed live 2026-11-28'; server/triggers.js calls it. Whether that server code is running in production cannot be seen from here, and making a test booking on the live site is not allowed in this audit. The Track page itself handles 'not found', 'offline' and 'too many tries' well (logs/t07_forms.log).
  - `site:assets/js/mf-track.js:50` — "UNVERIFIED — track <-> booking link (parity §2.6): a package booking"
  - `console:functions/booking-track-mirror.js:13` — "booking did not exist (`{found:false}`, confirmed live 2026-11-28 —"
- **5. Current condition:** Unknown. If the server piece is not live, every customer who books and then taps 'Track this application' is told 'No request found'.
- **6. Why it is a problem:** 'Track' has five places in the menus. If it fails for the customers who have just paid, it does harm instead of good.
- **7. Recommended solution:** The owner or a staff member opens a recent real package booking and a recent visa application in the staff console, copies each reference and enters it on /track. If both are found, nothing more is needed. If either shows 'No request found', deploy the server module before promoting Track any further. Only if there is no recent booking to try, make one clearly labelled test booking and cancel it in the console afterwards (do not delete records).
- **8. Priority:** Medium — Needs information from the owner
- **9. Expected business benefit:** Certainty that the tracking promise on the success screens is kept.
- **10. Expected technical or SEO benefit:** Confirms the booking-to-track mirror is deployed and working end to end.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections; 1 confirmed, relabelled (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged because the second report (carry the reference in the link so it need not be retyped) is explicitly conditional on the first. One real test booking by the owner or developer settles it; the audit could not make one.
- **Merged from:** A03-28 (UI/UX): Not confirmed: does a new booking or visa reference show up on the Track page? Both success screens send customers there; AQC-06 (Chief Auditor QC: functional flow testing): Result screens make the customer retype an 18-character reference on Track; a link that carries it is ignored

### M-046 — The most prominent WhatsApp buttons open an empty chat: 678 of 1,098 WhatsApp links carry no message or page name

- **1. Issue:** The most prominent WhatsApp buttons open an empty chat: 678 of 1,098 WhatsApp links carry no message or page name
- **2. Affected page or component:** Home page main button, header 'Enquire', phone menu 'WhatsApp Enquiry', footer and top-bar 'WhatsApp' on all 168 pages; WhatsApp buttons site-wide
- **3. Responsible specialist:** UI/UX (Agent 03); Conversion Rate Optimization (Agent 15); Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** Rendered crawl (scratchpad/agents/03/crawl.json): 249 WhatsApp links inside page content carry a ready-written message (good). The links with no message are the most visible ones: top bar, header 'Enquire', phone menu 'WhatsApp Enquiry →' and footer 'WhatsApp' on every page, and the home page's main button 'WhatsApp Enquiry'. There are 50 different labels on WhatsApp links in page content (for example 'Enquire on WhatsApp' 68 times, 'Apply on WhatsApp' 41, 'Ask our travel assistant' 26, 'Plan on WhatsApp' 20, 'Get a quote on WhatsApp' 12). 'Download PDF brochure' in the booking form downloads nothing: it opens a WhatsApp chat asking for the brochure. 'Enquire →' in the fixed bar means the booking form on Umrah packages and a WhatsApp chat on tour pages. The home page 'Air ticketing' card says 'Flights →' and opens WhatsApp, although a Flights page exists.
  - `site:index.html:133` — "<a class="btn btn-primary" href="https://wa.me/923257359610" target="_blank" rel="noopener">WhatsApp Enquiry</a>"
  - `site:index.html:110` — "<a class="btn btn-outline header-cta" href="https://wa.me/923257359610" target="_blank" rel="noopener">Enquire</a>"
- **5. Current condition:** The buttons most people tap open WhatsApp with a blank message box, so the customer must explain from scratch and your staff cannot see which page they came from.
- **6. Why it is a problem:** A ready-written first message makes it far more likely that the visitor presses send, and it lets staff answer the right question straight away.
- **7. Recommended solution:** Give every WhatsApp button a starting message that names the page, for example 'Assalam-o-Alaikum, I am looking at Economy Umrah on your website and want to ask about…'. Reduce the labels to four: 'WhatsApp us', 'Ask about this on WhatsApp', 'Apply on WhatsApp', 'Book online'. Rename 'Download PDF brochure' to 'Get the brochure on WhatsApp'. Point 'Flights →' to the Flights page.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** More chats started, each arriving with context; consistent wording that customers learn once.
- **10. Expected technical or SEO benefit:** One helper builds every WhatsApp link.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed, relabelled; 1 confirmed with corrections (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Three reports, rated Medium, Low and Enhancement: ruled Medium because staff cannot tell which page a chat came from and nothing else records it (M-027). The wording of the first line is the owner's to approve.
- **Merged from:** A03-17 (UI/UX): The most prominent WhatsApp buttons open an empty chat; button names vary (50 labels; 'Download PDF brochure' opens WhatsApp); A15-22 (Conversion Rate Optimization): Menu, header and footer WhatsApp links and the home page's main button open an empty chat with no message or page name; A18-14 (Analytics, Tracking & MarTech): Make WhatsApp chats say where they came from: 678 of 1,098 WhatsApp links open an empty chat

### M-047 — On /umrah-packages a script deletes the 'Book now' button from the three Umrah package cards

- **1. Issue:** On /umrah-packages a script deletes the 'Book now' button from the three Umrah package cards
- **2. Affected page or component:** /umrah-packages (#pkgList); cause in assets/js/main.js renderList(), lines 162-190 and 214
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** umrah-packages/index.html line 171 contains, for each of the three Umrah packages, both "View package" and a primary button `Book now` linking to /book/<id>. main.js runs renderList() on every load, empties #pkgList and rebuilds the ten cards from its own template, which has only one button; the string "Book now" does not occur anywhere in main.js. Checked in a real browser on the local copy (script list_diff.cjs): cards 1-3 differ, with scripts off the text ends "View package -> Book now ->", with scripts on it ends "View package ->"; script js_overwrite.cjs reports 3 links lost on this page and on no other. Evidence screenshot umrah-packages--mobile-s03.jpg shows the Economy Umrah card with a single "View package" button.
  - `site:umrah-packages/index.html:171` — "<a class="btn btn-primary" href="/book/umrah-economy-15">Book now →</a>"
  - `site:assets/js/main.js:185` — "var cta=p.kind==='umrah'?'View package →':'View tour →';"
- **5. Current condition:** The page file was given a "Book now" button, but the script that draws the list was not updated, and it replaces the file's cards a moment after the page opens. Visitors never see the button; Google, which reads the file, does.
- **6. Why it is a problem:** This is the main selling page. The primary button on each Umrah card is removed for every visitor, so the only way to book is to open the package page first.
- **7. Recommended solution:** Stop renderList() from running on first load when #pkgList already has cards (one-line guard at main.js line 214), and add the "Book now" link to the card template at line 186 so the cards keep it after a visitor uses a filter. Confirm with the owner that the button is wanted.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Restores a one-tap path from the packages list to the booking form for the three Umrah packages.
- **10. Expected technical or SEO benefit:** The rendered page matches the HTML file; removes a full re-build of ten cards on every load of the listing page.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 1, approval pack A5)
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from High: the cards still lead to the package page, which has the booking button, so one extra tap is added and no route is lost. The owner confirms the button is wanted.
- **Source:** A06-06

### M-048 — 11 visa pages give two prices for one visa: a fee table, then a different range in the text and in the answer block below it

- **1. Issue:** 11 visa pages give two prices for one visa: a fee table, then a different range in the text and in the answer block below it
- **2. Affected page or component:** 14 /visas/<country> pages carry the note; 11 show a different figure from the table (worst: /visas/schengen, then /visas/uae)
- **3. Responsible specialist:** Competitor & Market Intelligence (Agent 19); Conversion Rate Optimization (Agent 15); Answer Engine Optimization (Agent 09)
- **4. Actual evidence:** The leftover note is recorded by A08-11 (14 files contain 'live SEO copy'). This lane adds the pricing consequence. On /visas/uae the table gives the 30-day single-entry adult fee as PKR 27,000 and the 60-day as PKR 40,000; the next paragraph gives 'approx PKR 20,000-32,000' and 'approx PKR 32,000-52,000' for the same two visas. A customer comparing with Sastaticket (from PKR 26,400) or Trips.pk (PKR 50,000) cannot tell which MavensFLY figure applies. Correction from the independent re-check: Add: 'Of the 14 pages with the note, 3 repeat the table figures (Azerbaijan, Singapore, United Kingdom), 10 give a range that contains the table fee (UAE, Canada, China, Egypt, Indonesia, Malaysia, Qatar, Thailand, Turkey, United States) and 1 contradicts it: /visas/schengen shows PKR 42,000 in the table and "total approx PKR 45,000-70,000" in the note.'
  - `site:visas/uae/index.html:156` — "Indicative fee (live SEO copy): 30-day single-entry approx PKR 20,000–32,000"
  - `site:visas/uae/index.html:155` — "<td>30 days · single entry (adult)</td><td class="num">PKR 27,000</td>"
- **5. Current condition:** One visa, two prices, one of them introduced by a note meant for the person who built the page.
- **6. Why it is a problem:** Visa buyers compare on price and speed. Two prices on one page invite the customer to expect the lower one and to distrust the page. It also undoes the benefit of surfacing the fee in A19-03.
- **7. Recommended solution:** Delete the words 'Indicative fee (live SEO copy)' and the duplicate price on all 14 pages and keep the fee table as the only price, after the owner confirms each table (question 10). On /visas/schengen the owner first decides whether PKR 42,000 or PKR 45,000-70,000 is right.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** One clear price per visa, which is what the cheaper rivals already show.
- **10. Expected technical or SEO benefit:** Removes text that contradicts the page's own fee data.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections; 1 not yet re-checked (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Merged. The skeptic recounted the 14 pages that carry the leftover note: 3 repeat the table, 10 give a range that contains the table's fee, and on Schengen the two do not overlap at all. The answers specialist reached the same 11 pages from the other side: the question-and-answer block, the part a search or AI system is most likely to lift, carries the wider range. The visible-fix branch removes the words '(live SEO copy)' but both figures remain; which fee is right is the owner's decision and no fee was changed. Also here: the UAE banner's 'from' price is the child rate. The Ramadan one-price point in one report is under M-035.
- **Merged from:** A19-07 (Competitor & Market Intelligence): 11 of 14 visa pages show a second, different price beside the fee table in a leftover 'live SEO copy' note; on the Schengen page the two do not overlap; A15-19 (Conversion Rate Optimization): Two different fees for one visa on the same page, a 'from' price that is the child rate, and three Ramadan hotel classes at one price; A09-04 (Answer Engine Optimization): Visa pages: the fee given in the question-and-answer block differs from the fee table on 11 of 19 country pages

### M-049 — Hajj page still urges registration before a 30 November 2026 deadline that has passed, and its title promises packages it does not sell

- **1. Issue:** Hajj page still urges registration before a 30 November 2026 deadline that has passed, and its title promises packages it does not sell
- **2. Affected page or component:** /hajj-packages
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08); Business Strategy & Model (Agent 01); Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Read on 2 Dec 2026. The page states three times that the private-scheme selection-and-payment deadline "is Monday 30 November 2026" and tells readers to register "now rather than after that window closes"; it also says the government quota "was reported full in September 2026". By the page's own dates both routes for Hajj 2027 have closed, yet the main button is still "Register your interest for Hajj 2027". One news report I read gives a different date for the same deadline — 20 November (https://www.arabnews.pk/pakistan/pakistan-sets-nov-20-deadline-to-select-and-pay-for-private-hajj-packages-3000305, published 4 Sep 2026) — so the date itself needs checking; either way it is in the past. Separately, the title and heading target "Hajj Packages Pakistan" while the page says "Explainer only — no Hajj packages sold here". The only page that links to it is /404.html. Related findings by colleagues: A01-12 reports the passed deadline. What this report adds: the title promises "packages" on a page that sells none, and what kind of page the searcher expects. Correction from the independent re-check: The page gives the deadline 'Monday 30 November 2026' four times in the visible text (lines 158, 163, 167, 175) and twice in the hidden question-and-answer data (line 86), not three times. Everything else in the evidence stands.
  - `site:hajj-packages/index.html:20` — "<title>Hajj Packages Pakistan — Scheme &amp; Registration | MavensFly</title>"
  - `site:hajj-packages/index.html:158` — "selection-and-payment deadline is <b>Monday 30 November 2026</b>."
- **5. Current condition:** A visitor today is urged to act before a date that has already gone, on a page whose title suggests packages for sale and whose text says none are sold.
- **6. Why it is a problem:** Hajj is the highest-value, highest-trust purchase in this market. Out-of-date deadline advice on a religious obligation damages trust in everything else on the site, and a "packages" title on a page with no packages sends the visitor straight back to the search results.
- **7. Recommended solution:** Owner decision first: does MavensFLY arrange Hajj through a licensed Hajj Group Organiser, or only advise? Then: (a) rewrite the deadline passages in the past tense with what a late applicant can still do (waiting list, Hajj 2028 timeline), checking the dates against the Ministry of Religious Affairs notice; (b) retitle to what the page really is, e.g. "Hajj 2027 from Pakistan — Cost, Government vs Private"; (c) if Hajj is sold through a partner, say who holds the licence and show the partner's package prices; (d) link the page from the footer.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Protects trust on the most sensitive topic; turns the page into a lead list for the next Hajj season instead of a dead end.
- **10. Expected technical or SEO benefit:** Title, heading and content agree on one search need (information about Hajj 2027 cost and schemes).
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Partly fixed, live since 3 December 2026 (release 3): a dated note on the page says the 30 November deadline has passed; the page's own text, its title and two answers still state the old deadline and need the owner's facts
- **Independent re-check:** 2 confirmed; 1 confirmed, relabelled (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Three reports, rated High, Medium and Medium: ruled Medium because the page is linked only from the 404 page today. It becomes urgent the moment the new menus (M-017) link to it, so correct it first. The deadline itself must be checked against the Ministry's notice; one specialist found press reports of 20 November.
- **Merged from:** A08-04 (On-page SEO & Keyword Strategy): Hajj page still urges visitors to register before a deadline that passed on 30 Nov 2026, and its title promises "packages" it does not sell; A01-12 (Business Strategy & Model): Hajj page still urges registration before a 30 November 2026 deadline that has passed; press reports give 20 November; A15-23 (Conversion Rate Optimization): The Hajj page urges visitors to register before a deadline of 30 November 2026, which passed two days before this audit

### M-050 — Pages contradict each other on what the price includes: meals, VIP hotels, 11 or 12 departure cities, group size

- **1. Issue:** Pages contradict each other on what the price includes: meals, VIP hotels, 11 or 12 departure cities, group size
- **2. Affected page or component:** /umrah-cost-from-pakistan against /package/umrah-economy-15, -executive-10 and -vip-7; /umrah-packages/5-days-umrah against /package/umrah-vip-7; /umrah-packages against the package pages; /flights against /group-tickets
- **3. Responsible specialist:** Business Strategy & Model (Agent 01)
- **4. Actual evidence:** The cost page says breakfast is included in Economy, half-board in Executive and board in VIP; all three package pages list meals under 'Not included'. The 5-day page describes VIP as 'five-star Haram-view hotels … and a dedicated coordinator'; the VIP page says no hotel is promised. The Umrah listing says 'Departures from 11 cities'; the package pages name 12. /flights says group fares start at '9–10+ passengers'; /group-tickets says 10+. All read in evidence/main_text.json and confirmed in the files.
  - `site:umrah-cost-from-pakistan/index.html:154` — "Breakfast is included in our Economy package, Executive adds half-board and VIP includes board"
  - `site:package/umrah-economy-15/index.html:157` — "<li>Meals, unless stated in your quote</li>"
- **5. Current condition:** A customer who reads two pages gets two different answers about what the price includes.
- **6. Why it is a problem:** The customer will hold the business to the more generous page. The owner's compliance notes put it well: a price the customer misunderstood is a price the desk has to argue about later.
- **7. Recommended solution:** Owner states once, per tier, what is truly included (meals, hotel class and distance, transport type, coordinator). Put that in one 'what is included' table and make every page repeat it word for word. Fix the city count and the group size.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Fewer disputes at quotation and after travel; staff quote from one agreed list.
- **10. Expected technical or SEO benefit:** One inclusion table reused across pages and structured data.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Kept separate from the missing hotel detail (M-036): here two pages give two different answers. The owner states once, per tier, what is included.
- **Source:** A01-14

### M-051 — Customers are told to pay into two personal 'Owner's accounts' although the payment page says 'official company account'

- **1. Issue:** Customers are told to pay into two personal 'Owner's accounts' although the payment page says 'official company account'
- **2. Affected page or component:** The payment step on /book/*, /visas/saudi-arabia-umrah and the 19 /apply-visa pages (the bank list built by main.js)
- **3. Responsible specialist:** Business Strategy & Model (Agent 01); Competitor & Market Intelligence (Agent 19)
- **4. Actual evidence:** main.js lines 298-312 list four accounts under two headings: two in the company's name and two in an individual's name, headed 'OWNER'S ACCOUNTS' (shown in my local run of the booking form on 2 Dec 2026). /info/payment-methods tells customers to transfer to 'our official company account'. The owner's compliance checklist records payment 'to the company bank account' as the expected practice. I have not copied the account numbers here; they are on the public pages.
  - `site:assets/js/main.js:312` — "<p class="bank-group">OWNER’S ACCOUNTS</p>"
  - `site:info/payment-methods/index.html:138` — "Transfer to our official company account and upload your receipt"
- **5. Current condition:** At checkout the customer sees company accounts and personal accounts side by side and is told to transfer to any of them.
- **6. Why it is a problem:** Pilgrims are routinely warned not to pay travel money into an individual's account. A personal name under a 'Pvt Ltd company' badge raises doubt at the moment of payment. Takings that land in personal accounts are also harder to reconcile and to defend at tax time.
- **7. Recommended solution:** Owner decision: either show company accounts only, or keep the personal ones with one honest line explaining why. Make the payment-methods page say exactly what checkout shows.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Removes a reason to hesitate at the payment step and keeps business money in business accounts.
- **10. Expected technical or SEO benefit:** One bank list, consistent with the published payment page.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged with the competitor view, which makes the same recommendation (show company-name accounts only, or explain the personal ones). The suggestion to add JazzCash, Easypaisa or cards is noted as the owner's choice and not recommended as a need: bank transfer or cash matches most rivals of this size.
- **Merged from:** A01-15 (Business Strategy & Model): Customers are told to pay into two personal 'Owner's accounts' although the payment page says 'official company account'; A19-10 (Competitor & Market Intelligence): Three of ten rivals take JazzCash, Easypaisa or cards and the most visible one publishes company-name accounts; decide MavensFLY's payment stance

### M-052 — The privacy page says receipts are seen 'only by our verification team'; every staff login with booking access can open them

- **1. Issue:** The privacy page says receipts are seen 'only by our verification team'; every staff login with booking access can open them
- **2. Affected page or component:** /info/privacy-policy; mf-booking.js and mf-visa.js; firestore.rules; functions/central-leads.js; functions/document-extract.js
- **3. Responsible specialist:** Security & Reliability (Agent 17); Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** What the page says (info/privacy-policy/index.html lines 138-141): it collects 'passport and CNIC information, photographs and payment receipts'; 'Payment receipts you upload are visible only to our verification team'; records are on 'secured systems'; customers may ask for deletion. What the code does: (1) the receipt image is written inside the booking record itself (mf-booking.js line 103), and that record is readable by every staff account with booking view rights and by the customer's own login (firestore.rules line 861). Passport, CNIC and photo go into bookings/<id>/documents, also on booking view (line 881). No 'verification team' group exists in the rules. (2) firestore.rules lines 115-117: a staff account whose permissions were never saved passes every permission check, a fallback the file itself calls deliberate and temporary. (3) The page does not say that the data is stored with Google (Firebase), in which country, or for how long. I found no clean-up job: server/crons.js has no deletion of old bookings or documents, and only the owner account may delete (rules lines 863 and 882). (4) Each lead is also copied to a Google Sheet (functions/central-leads.js) and supplier confirmations carrying passenger names are sent to an outside AI service to be read (functions/document-extract.js line 340). The page names no such processors. (5) The page tells readers its own wording is a placeholder (line 137; reported as A01-08). (6) docs/COMPLIANCE.md covers licences only; it has no section on personal data. Not checked: the database's region and what the staff permission screen actually holds (no Firebase access). Which Pakistani law applies is a question for a lawyer; I make no legal claim.
  - `site:info/privacy-policy/index.html:140` — "Payment receipts you upload are visible only to our verification team."
  - `site:assets/js/mf-booking.js:103` — "receiptUrl: v.receiptDataUri || null,"
- **5. Current condition:** The site takes the most sensitive documents a person has (passport, CNIC, bank receipt) and keeps them in database records with no retention period. The privacy page promises a narrower audience for receipts than the access rules enforce, and does not say that data is stored on Google's cloud service, copied to a Google Sheet, or how long it is kept. Deletion on request is possible by hand (the owner account can delete), but there is no routine for it.
- **6. Why it is a problem:** A privacy promise that the system does not keep is a trust and legal exposure, most of all for Umrah and visa customers who hand over identity documents. If a staff account is ever misused or a complaint is made, the published promise is what the business will be measured against.
- **7. Recommended solution:** Owner decisions first: how long to keep documents after travel (for example 90 days), and who may see them. Then: (1) in the console, save permissions for every staff account so the fallback no longer applies, and give receipt and document access only to the people who verify payments; (2) move the receipt out of the booking record into the documents list (first step of A05-08) so list screens never carry it; (3) add a monthly job on the API server that deletes document records older than the agreed period and logs what it removed; (4) rewrite the privacy page to match: what is collected, that it is stored on Google's cloud service, the retention period, who it is shared with (airlines, hotels, visa authorities, the Google Sheet used for supplier requests, the AI reading service for supplier documents), and how to ask for deletion; have a lawyer review it. Combine with A18-13 (website statistics and consent) and A15-15 (link the page from the payment step).
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The promise customers read matches what happens to their passport; less to lose if an account is ever misused.
- **10. Expected technical or SEO benefit:** Least-privilege access to identity documents, a retention job, and smaller booking records.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections; 1 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged with the analytics specialist's point that the page must also describe website statistics before any tag is switched on: one page, one rewrite. Downgraded from High because the page already declares itself placeholder wording and is rewritten under M-012; the retention period and who may see documents are owner decisions. This is professional advice, not legal advice. Title corrected after the skeptic's re-check: the page is silent on where data is kept, for how long and which outside services process it, which are omissions to fill, not promises broken.
- **Merged from:** A17-06 (Security & Reliability): Privacy page says receipts are seen 'only by our verification team'; the system shows them to every staff account with booking access, and the page names no storage, retention or processors; A18-13 (Analytics, Tracking & MarTech): Before analytics or ad tags go live: add a website-statistics section to the privacy page and decide on consent for UK and EU visitors

### M-053 — The Sign In / Create account page is live but not connected: it answers 'Preview: sign-in is not connected in this preview'

- **1. Issue:** The Sign In / Create account page is live but not connected: it answers 'Preview: sign-in is not connected in this preview'
- **2. Affected page or component:** /account
- **3. Responsible specialist:** UI/UX (Agent 03)
- **4. Actual evidence:** Local test (scratchpad/agents/03/t07_forms.cjs, logs/t07_forms.log): 'Sign In' with an email and password shows 'Preview: sign-in is not connected in this preview. On the live site this signs you in to your travel hub.'; 'Create My Account' shows the same; 'Forgot password?' shows 'Preview: on the live site a password reset link would be sent to visitor@example.com.' Network requests made: 0. The page promises 'One account for every request, booking and quote'. It is not linked from any page and is not in the sitemap, but it is served to anyone who has the address. Screenshot: scratchpad/agents/03/shots/proof-19-account-sign-in-not-connected.jpg.
  - `site:assets/js/group-e.js:308` — "Preview: sign-in is not connected in this preview. On the live site this signs you in to your travel hub."
  - `site:account/index.html:129` — "<p class="lede">One account for every request, booking and quote</p>"
- **5. Current condition:** A page offers customer accounts that do not exist, and tells the visitor so in developer language.
- **6. Why it is a problem:** Anyone who reaches it (an old link, a search result, a typed address) meets a dead end and a message that the site is a 'preview'.
- **7. Recommended solution:** Remove the page and send /account to /track until real accounts exist. Decide whether accounts are needed at all: your forms already use the WhatsApp number as the customer's identity.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** No dead-end page; one clear way for customers to check a booking.
- **10. Expected technical or SEO benefit:** Removes unused sign-in code from every page's script.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Not fixed by the builder's-notes fix (M-011). The owner decides whether customer accounts are wanted at all; until then send /account to /track.
- **Source:** A03-19

### M-054 — The business name is written at least seven ways: the logo and bank accounts say 'Mavens Fly', the website 'MavensFLY' or 'MavensFly'

- **1. Issue:** The business name is written at least seven ways: the logo and bank accounts say 'Mavens Fly', the website 'MavensFLY' or 'MavensFly'
- **2. Affected page or component:** Structured data name on 167 pages; visible text on 168 pages; bank details on 19 /apply-visa pages; owner documents
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13); Branding & Corporate Identity (Agent 02)
- **4. Actual evidence:** Counts from the site's 174 HTML files: 'MavensFLY Travel & Tours' 1,008 times on 168 pages (the visible brand); 'MavensFly Travel & Tours' 376 times on 168 pages (titles, share tags); 'MavensFly Travel And Tours Pvt Ltd' 206 times on 167 pages (the name given to Google, and the 'Status' line); 'MavensFly Travel And Tours (Pvt) Ltd' once (Lahore page); 'MavensFly Travel & Tours — <City>' on 24 pages; 'MavensFly Travel' as a title ending on 12 pages; and the bank account titles 'MAVENS FLY TRAVEL AND TOURS (SMC-PRIVATE)' and '… SMC PVT LTD' on 19 pages each. The logo and the banner in the office photo read 'Mavens FLY — Travel and Tours' (two words). The owner's to-do file says the Google profile is found under 'Mavens FLY Travel And Tours' (docs/OWNER-TODO.md line 133); the directory kit says to use 'MavensFly Travel And Tours (Pvt) Ltd' (docs/BACKLINKS.md line 10); a public job-board profile (https://www.mustakbil.com/companies/company/138370) reads 'Mavensfly Travel and Tours'.
  - `site:index.html:47` — ""name": "MavensFly Travel And Tours Pvt Ltd","
  - `site:apply-visa/azerbaijan/index.html:205` — "<b>MAVENS FLY TRAVEL AND TOURS (SMC-PRIVATE)</b>"
- **5. Current condition:** The logo, the office banner, the bank accounts and (according to the to-do file) the Google profile say 'Mavens Fly' as two words. The website text, and the name it gives Google, say 'MavensFly' or 'MavensFLY' as one word. The company type is 'Pvt Ltd' on the site but 'SMC-Private' on the bank accounts.
- **6. Why it is a problem:** Google decides that a website, a map listing and a directory entry are the same business by matching name, address and phone. Every different spelling weakens that match. For customers there is a second problem: they are asked to transfer money to an account whose title does not exactly match the company name shown on the site, and that is the moment people hesitate.
- **7. Recommended solution:** The owner confirms three things: the exact registered name on the SECP certificate, the exact name on the office signboard, and the exact name on the Google profile. Then use two forms only. PUBLIC NAME — the same on the signboard, the Google profile, Facebook, Instagram, directories and the structured data 'name'. LEGAL NAME — exactly as registered, used for the 'Government Registered' line, the bank details and the structured data 'legalName'. Put the other spellings people type ('MavensFly', 'MavensFLY', 'Mavens Fly') in 'alternateName'. The logo styling does not have to change. Do not rename a verified Google profile unless the name on it is wrong: a name edit can trigger re-verification.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** One recognisable name everywhere, and a bank-transfer screen that matches the company name the customer was shown.
- **10. Expected technical or SEO benefit:** A consistent name for Google's matching of the site, the profile and other listings.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Brand and local specialists counted the same variants. The owner confirms the registered name, the signboard name and the Google profile name; then two forms only, one public and one legal.
- **Merged from:** A13-07 (Local SEO & Google Business): The business name is written at least seven ways; the registered name on the bank accounts differs from the one given to Google; A02-03 (Branding & Corporate Identity): The name appears three ways on the first screen of the home page: 'Mavens FLY' (logo), 'MAVENSFLY' (capitals label), 'MavensFly' (first sentence)

### M-055 — Public facts disagree: founding year (2014 on the site, 2022 on a job board) and the office building's name and road

- **1. Issue:** Public facts disagree: founding year (2014 on the site, 2022 on a job board) and the office building's name and road
- **2. Affected page or component:** /about; the address everywhere; the Google profile's opening date; future listings
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** about/index.html line 138 says 'Trusted since 2014' and line 149 '10+ Years of Expertise'. The company's public employer profile at https://www.mustakbil.com/companies/company/138370 (read 2 Dec 2026) shows 'Founded Jan 2022'. The site writes the building as 'City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township'. Public pages describe a 'City Star Shopping Centre', 'Center' or 'Mall' on 'Peco Road' or 'Model Town Link Road': https://www.zameen.com/blog/city-star-shopping-centre-lahore.html (14 Sep 2021), https://wall.pk/lahore/city-star-shopping-center/ (updated 14 Oct 2026) and one entry in the Punjab tourist-services list https://dts.punjab.gov.pk/system/files/RENEWED.pdf (27 Feb 2026) for another agency at 'City Star Shopping Mall, Peco Road'. I could not confirm that this is the same building. A search of OpenStreetMap on 2 Dec 2026 returned nothing for 'City Star Centre, Township, Lahore'.
  - `site:about/index.html:138` — "Trusted since 2014"
- **5. Current condition:** Two different start years are public. The office building appears under at least three names and two road descriptions, and the site uses a fourth.
- **6. Why it is a problem:** Google's profile asks for an opening date and a map pin on a named building. If the site, the profile and other listings disagree, Google trusts each a little less — and a customer in a rickshaw may be taken to the wrong road.
- **7. Recommended solution:** The owner confirms the year the business started, and the building's name and road exactly as the Google Maps pin shows them. Use that single version on the site, the Google profile and every listing, and correct the job-board profile. If the building is commonly known by another name, add it in brackets on the contact page, for example 'City Star Centre (City Star Shopping Centre)'.
- **8. Priority:** Medium — Needs information from the owner
- **9. Expected business benefit:** One set of facts everywhere; customers and couriers find the right building.
- **10. Expected technical or SEO benefit:** Consistent business facts (founding date, address) across the site, the profile and other listings.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Only the owner knows which is right. Related to M-013, kept separate because it also concerns listings outside the website.
- **Source:** A13-15

### M-056 — City pages promise local operations (monthly Karachi departures, local document collection, Pashto help) only the owner can confirm

- **1. Issue:** City pages promise local operations (monthly Karachi departures, local document collection, Pashto help) only the owner can confirm
- **2. Affected page or component:** /umrah-packages/karachi, /islamabad, /multan, /peshawar, /lahore, /quetta, /faisalabad and the other city pages
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** Read from the page files. Karachi: 'We operate monthly group departures from Karachi with a group leader' and 'with local document collection and airport transfer arranged for you' (umrah-packages/karachi/index.html lines 186–187). Islamabad: 'Coordinated monthly group departures leave from Islamabad with a leader'. Multan: 'We arrange monthly and seasonal group departures from Multan'. Peshawar: 'Group departures for Peshawar and KP run monthly' and 'Can you help in Pashto? Yes.' (line 224). Quetta: packages 'start at PKR 285,000 …' including 'return airfare from Quetta International Airport (UET)' (line 137) — the same price as Lahore, although the same page says most Quetta travellers first fly to Karachi. Karachi: 'A large share of our travelers have never been to our office.' I have no way to check any of these.
  - `site:umrah-packages/karachi/index.html:186` — "We operate monthly group departures from Karachi with a group leader, scaling up for Rajab, Shaban and Ramadan"
  - `site:umrah-packages/karachi/index.html:187` — "with local document collection and airport transfer arranged for you."
- **5. Current condition:** The pages describe an operation with regular group departures, group leaders and document collection in several cities, run from one Lahore office.
- **6. Why it is a problem:** These are the specific promises that make a Karachi or Peshawar customer choose MavensFLY. If any is not delivered, the customer has it in writing. If all are true, they are strong selling points and deserve dates and details.
- **7. Recommended solution:** The owner goes through the list city by city and marks each claim true or not. Keep the true ones and make them concrete (the next group departure date, who collects documents and how). Reword the rest to what really happens, for example 'private departures on your dates; group departures leave from Lahore'. For Quetta, show the real starting price with the connection included.
- **8. Priority:** Medium — Needs information from the owner
- **9. Expected business benefit:** City pages that promise only what the Lahore team actually delivers: fewer disputes and stronger selling points.
- **10. Expected technical or SEO benefit:** Verified, specific facts are what make a city page useful rather than a doorway page.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** These are the 'Umrah packages from <city>' pages, not the 'travel agency in <city>' pages of M-022. Keep what is true, reword the rest.
- **Source:** A13-12

### M-057 — No written brand or writing rules: the tagline is on only 3 pages, six service lines describe the company, and About uses a different voice

- **1. Issue:** No written brand or writing rules: the tagline is on only 3 pages, six service lines describe the company, and About uses a different voice
- **2. Affected page or component:** Both repositories, all customer documents and all profiles
- **3. Responsible specialist:** Branding & Corporate Identity (Agent 02); Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** I searched the console repository's docs folder and the site repository for a brand or style guide: there is none. The nearest things are code comments in lib/core/constants/app_constants.dart and lib/core/design/typography.dart. The inconsistencies in A02-01 to A02-07 and those colleagues found (A13-07 name, A13-08 address, A08-13 titles, A04-08 type sizes) all come from the same gap: each page and document was written without a shared reference. The proposed sheet is in my report under 'Brand rule sheet for approval'.
  - `console:lib/core/constants/app_constants.dart:1` — "/// Company-wide constants for MavensFly Travel & Tours."
- **5. Current condition:** Brand decisions live in programmers' comments and in people's memory.
- **6. Why it is a problem:** Without one approved page, every new web page, PDF, post or listing re-opens the same choices, and the results drift apart again within weeks of any clean-up.
- **7. Recommended solution:** The owner reviews the one-page rule sheet in the report, corrects it and approves it. It then becomes docs/BRAND.md in the console repository and the reference for every fix in this audit. It fixes: the written name and the legal name; which logo version is used at which size; the three brand colours and what each is for; the two typefaces; voice rules and the spelling list; the exact trust line; the one address, phone, email and service line. Three conditions: merge it with the house style sheet proposed in A14-13 so there is one document; take the trust-line rules from docs/COMPLIANCE.md and app_constants.dart as they stand; and change the colour rule so that small text and labels on white or pale backgrounds use the darker accent #0063BE (as the site does now), keeping #0E7BDA for large text, icons, borders and text on navy.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The owner decides the brand once instead of correcting it page by page.
- **10. Expected technical or SEO benefit:** A single reference that automated checks can test pages against.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections; 2 confirmed; 1 confirmed, relabelled (of 5 specialist findings merged here)
- **Chief Auditor's ruling:** Three brand findings with one remedy: a one-page rule sheet the owner corrects and approves. Accepted as a reference for the other fixes, not as a rewrite of pages that already read well; the About page is the one page to rewrite. The content specialist adds a one-page house style sheet (voice, prices, dates, claims) and the evidence for it: 'travellers' and 'travelers' split almost evenly, 'enquiry' and 'inquiry', 1,717 long dashes. Accepted as one sheet together with the brand rules. A site-wide spelling pass is polish and is not accepted as a job of its own; it rides along with changes that touch those pages anyway.
- **Merged from:** A02-11 (Branding & Corporate Identity): No written brand rules exist: approve a one-page rule sheet (name, logo, colours, type, voice, trust line, contact details); A02-05 (Branding & Corporate Identity): The tagline 'Where Devotion Meets Destination' is declared on 167 pages but shown on 3; six different service lines describe the company; A02-06 (Branding & Corporate Identity): Two voices: most pages are plain and honest, the About page is brochure language with American spelling and unproven superlatives; A14-13 (Content Strategy & Copywriting): Adopt a one-page house style sheet: voice, words to use and avoid, how to write prices, dates and claims; A14-12 (Content Strategy & Copywriting): No house style: 'travellers' and 'travelers' split almost evenly, 'enquiry' and 'inquiry', 'Turkey' and 'Türkiye', 1,717 long dashes

### M-058 — A script lists every visa country and every guide twice: /visas shows 40 cards for 20 countries and /faqs shows 52 guide rows for 26

- **1. Issue:** A script lists every visa country and every guide twice: /visas shows 40 cards for 20 countries and /faqs shows 52 guide rows for 26
- **2. Affected page or component:** /visas (20 cards in the HTML, 40 on screen) and /faqs (26 guide rows in the HTML, 52 on screen); assets/js/main.js
- **3. Responsible specialist:** Technical SEO (Agent 07); UI/UX (Agent 03); Pre-rendering, SSR & Frontend Performance (Agent 06); Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** The HTML of /visas already contains the 20 visa cards and the HTML of /faqs already contains the 26 guide rows. assets/js/main.js lines 216-235 then builds both lists again and appends them to the same containers without emptying them first. Measured in a browser on the local copy: with scripts off #visaGrid has 20 cards and #guideList has 26 rows; with scripts on, 40 and 52, every title appearing twice. evidence/SWEEP.md line 275 records the same effect (/visas: 409 words in the HTML, 780 rendered). It is visible in the audit screenshots visas--desktop-s01.jpg and s02.jpg ('Saudi Arabia — Umrah' appears again after 'Greece') and faqs--desktop-s03.jpg. /umrah-packages is not affected: its list is replaced, not appended (10 items with and without scripts). Related: A08-02 notes the doubled visa list; this entry gives the cause in the script and adds /faqs.
  - `site:assets/js/main.js:218` — "if(g) VISAS.forEach(function(v,i){"
  - `site:assets/js/main.js:226` — "g.appendChild(card);"
- **5. Current condition:** Visitors on the visa page scroll through every country twice, and on the FAQ page through every guide twice. Google, which runs scripts when it renders a page, sees the doubled version too.
- **6. Why it is a problem:** It looks like a mistake on two of the five pages in the main menu, doubles the length of the page on a phone, and gives search engines a rendered page that differs from the HTML with every link and sentence repeated.
- **7. Recommended solution:** In assets/js/main.js delete the two blocks that build the lists (the VISAS.forEach block and the GUIDES.forEach block, lines 217-235), since the HTML already holds them; or guard each with a check that the container is empty ('if(g && !g.children.length)'). Do this together with A07-02 so the visa cards exist in one place only.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Two key pages become half as long and stop looking broken.
- **10. Expected technical or SEO benefit:** Rendered page equals the HTML; no duplicated links or text for crawlers that run scripts.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 1, approval pack A2)
- **Independent re-check:** 3 confirmed; 1 confirmed, relabelled (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Four reports, two rated High and two Medium: ruled Medium because nothing is lost, the pages are only twice as long and look unfinished.
- **Merged from:** A07-12 (Technical SEO): A script adds the visa list and the guides list a second time, so /visas shows 40 cards and /faqs shows 52 guide rows; A03-06 (UI/UX): Visa hub shows all 20 visa entries twice (40 cards) and the FAQ page lists all 26 guides twice, each with a raw web address under it; A06-05 (Pre-rendering, SSR & Frontend Performance): /visas shows every country card twice (40 cards) and /faqs lists every guide twice (52 rows); A15-25 (Conversion Rate Optimization): The visa hub and the FAQ page show their lists twice: 40 visa cards for 20 countries, 52 guide links for 26

### M-059 — The 'keep out of Google' rule on 23 form pages (19 visa forms, 3 booking forms, sign-in) was lost in the move to the new site

- **1. Issue:** The 'keep out of Google' rule on 23 form pages (19 visa forms, 3 booking forms, sign-in) was lost in the move to the new site
- **2. Affected page or component:** 19 /apply-visa/<country> pages, 3 /book/<package> pages, /account (and /services, which the old site also excluded)
- **3. Responsible specialist:** Technical SEO (Agent 07); On-page SEO & Keyword Strategy (Agent 08); Google Search & Indexing (Agent 12)
- **4. Actual evidence:** The old storefront marked these addresses 'noindex, nofollow' with an X-Robots-Tag header: firebase.json lines 133-153 and docker/nginx.conf lines 216-222 in this repository, with the reason written in the comment above them ('application forms; the /visas/* country pages are the indexable surface, not the form'). The new site's nginx.conf sets only a Cache-Control header and has no X-Robots-Tag line. evidence/live.json: 0 of 174 live routes return an x-robots-tag header. inventory.json: the only pages with a robots meta tag are the 6 redirect stubs and 404.html; /apply-visa/turkey, /book/umrah-economy-15 and /account each carry a canonical tag pointing to themselves and return 200. These pages are near-copies of each other: 169 of the 171 pairs of apply-visa pages are at least 50% identical (median 0.59, highest 0.75) and the three booking pages are 94% identical (INVENTORY.md lines 430-434). Each also ships a hidden 'not found' message in its HTML (for example 'Visa not found.' in apply-visa/uae/index.html line 135). Related: A08-09 lists the same pages from the content side; this entry adds that the previous site excluded them on purpose and gives the tested header rule.
  - `console:docker/nginx.conf:216` — "~^/apply-visa/[^/]+$ "noindex, nofollow";"
  - `console:firebase.json:133` — ""source": "/apply-visa/**", "headers": [ { "key": "X-Robots-Tag", "value": "noindex, nofollow" }"
- **5. Current condition:** Twenty-three form pages that the previous version of the site deliberately told search engines not to index are now ordinary indexable pages at the same addresses. Whether Google has picked them up is not measured (no Search Console access).
- **6. Why it is a problem:** They are forms, not information: thin, almost identical to each other, and they compete with the real pages for the same words ('Apply for a Turkey Visa' against 'Turkey Visa for Pakistanis 2026'). Search engines that index many near-identical pages tend to trust the whole site less, and may show the form instead of the page with the fees.
- **7. Recommended solution:** Add to nginx.conf (tested on a private copy of the site, real pages unchanged): a map 'map $uri $mf_robots_tag { default ""; ~^/apply-visa/ "noindex, follow"; ~^/book/ "noindex, follow"; ~^/account(/|$) "noindex, follow"; }' above the server blocks, and 'add_header X-Robots-Tag $mf_robots_tag always;' next to the existing Cache-Control line. For safety also put <meta name="robots" content="noindex,follow"> in the head of those 23 files, so the rule survives a change of server. Use 'follow' rather than the old 'nofollow' so links on these pages still count. Do not block them in robots.txt: a crawler must be able to fetch a page to see the noindex. Keep them out of sitemap.xml (they already are). /track is a similar utility page (146 words); adding it to the map is optional. /services is handled in A07-18. The same file serves staging.mavensflytravel.com (it did not answer during the live checks). So that a test host can never be indexed if it returns, add 'map $host $mf_host_robots_tag { default ""; staging.mavensflytravel.com "noindex, nofollow"; }' and a second 'add_header X-Robots-Tag $mf_host_robots_tag always;' (tested: every response for that host name carried the header, the main host carried none).
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Google sees one clear page per visa and per package, the informative one, instead of a choice between the page and its form.
- **10. Expected technical or SEO benefit:** Removes 23 thin near-duplicate URLs from the indexable set and restores a rule the project had already decided on.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 2 confirmed; 1 confirmed with corrections (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Two reports of the same lost rule; batch 1 restores it on the 23 form pages. The indexing specialist, recounted by its skeptic, sets this in a wider count: 47 of the 167 pages open to Google are forms, empty pages or repeats. The other 24 are ruled where their fix lies: /reviews and /news (M-115; the old site also kept /news out of search), /services and its 8 pages (M-065), the 11 city pages (M-022) and the 5-day page (M-067). /track is new: keep it out of Google only if the owner agrees. Rated High there; kept Medium here because no effect on this site has been measured and the serious part, the city pages, is already High under M-022.
- **Merged from:** A07-03 (Technical SEO): The 'keep out of Google' rule on 23 form pages was lost in the move to the static site; A08-09 (On-page SEO & Keyword Strategy): 24 form and empty pages (19 visa forms, 3 booking forms, sign-in, news) are open to Google; an empty reviews page is in the sitemap; A12-02 (Google Search & Indexing): 47 of the 167 pages open to Google are forms, empty pages, repeats or city copies; the fix waiting on the branch covers 23

### M-060 — sitemap.xml is an unchanged copy of the old site's file: all 133 dates are older than the pages, and nothing regenerates it

- **1. Issue:** sitemap.xml is an unchanged copy of the old site's file: all 133 dates are older than the pages, and nothing regenerates it
- **2. Affected page or component:** sitemap.xml (133 URLs)
- **3. Responsible specialist:** Technical SEO (Agent 07); AIO & AI Search Readiness (Agent 11)
- **4. Actual evidence:** diff -q between sitemap.xml in the site repository and web/sitemap.xml in this (old storefront) repository reports no difference: the file was copied across, not rebuilt. Every one of the 133 lastmod dates lies between 2026-10-29 and 2026-11-18. git log in the site repository shows every page file was first committed on 2026-11-21 and last changed on 2026-11-22 (130 files) or 2026-11-28 (3 files), so 133 of 133 dates are earlier than the file they describe. The old project produced these dates with a build step (tool/seo/lastmod.json in this repository); the static site has no build step and no script that writes the sitemap, so the dates can never change by themselves. Coverage: 34 of the 167 real pages are not in the file. 25 of them are forms, utility pages or an empty page and are rightly left out (19 /apply-visa, 3 /book, /account, /track, /news); the other 9 are /services and its 8 sub-pages (A07-18). No other page that deserves a place is missing. The file also lists /reviews (line 105), a page whose content is 'No reviews published yet'. Google's sitemap documentation (read 2 December 2026) says it uses lastmod only 'if it's consistently and verifiably accurate' and that the value 'should reflect the date and time of the last significant update to the page'.
  - `site:sitemap.xml:3` — "<url><loc>https://mavensflytravel.com/</loc><lastmod>2026-11-13</lastmod></url>"
  - `site:sitemap.xml:105` — "<url><loc>https://mavensflytravel.com/reviews</loc><lastmod>2026-11-09</lastmod></url>"
- **5. Current condition:** The sitemap tells search engines that nothing on the site has changed since mid-November or earlier, although every page was rebuilt as a new HTML file on 21 November, and it will keep saying so after every future edit.
- **6. Why it is a problem:** The 'last changed' date is how a search engine decides which pages to re-read first. If the dates are plainly wrong the engine stops trusting them for the whole site, and new or corrected prices take longer to show up in search results.
- **7. Recommended solution:** Generate sitemap.xml with a small script run before every publish, instead of editing it by hand. Rules: (1) one entry for every folder that contains an index.html; (2) skip a page if it has a meta refresh (redirect stub), a noindex tag, or a canonical that is not its own address; (3) skip the families kept out of Google: /apply-visa/*, /book/*, /account, /track, and /reviews and /news until they have content, and /services/* if they are redirected (A07-18); (4) loc = https://mavensflytravel.com + the folder path, no trailing slash; (5) lastmod = the date of the last git commit that touched that page's index.html (git log -1 --format=%cs), or better, the date its main text last changed, as the old project's lastmod.json did; (6) no priority or changefreq (Google ignores both). I ran a 40-line prototype of these rules against the current files: it produces 133 URLs (today's list minus /reviews, plus /services), 130 dated 2026-11-22 and 3 dated 2026-11-28. Then resubmit the sitemap in Search Console and Bing Webmaster Tools.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Price and package changes are picked up by Google sooner because the site tells the truth about what changed.
- **10. Expected technical or SEO benefit:** Accurate, self-maintaining sitemap; pages can no longer be forgotten or left in by mistake.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 1 confirmed; 1 not yet re-checked (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** The fix branch corrects the dates and removes the empty /reviews page. The report also asks for the file to be generated before every publish; that belongs to the release checks (M-108). The AI-readiness specialist widens it: nothing tells a crawler when a single page changed. All 167 pages return the same Last-Modified time (the moment the site image was built) and all 26 guides share one hidden date. Batch 1 corrects the sitemap dates only; taking each page's date from its change history at publish time is the same script and is still to be built. Never stamp today's date on a page that did not change.
- **Merged from:** A07-06 (Technical SEO): sitemap.xml is an unchanged copy of the old site's file: all 133 dates are older than the pages, and nothing regenerates it; A11-02 (AIO & AI Search Readiness): No page tells a machine when it last changed: all 167 pages carry the same date stamp, the day the site was published

### M-061 — Five old addresses that the previous site redirected (three Umrah, two promotion) now return 'Page not found'

- **1. Issue:** Five old addresses that the previous site redirected (three Umrah, two promotion) now return 'Page not found'
- **2. Affected page or component:** /mavensfly-umrah-packages, /28-days-umrah-packages, /ramadan-umrah-package, /saudi-airline-promo-2026 (and its former target /promo/saudi-promo-tickets)
- **3. Responsible specialist:** Technical SEO (Agent 07)
- **4. Actual evidence:** The old storefront's server rules redirect ten old addresses (docker/nginx.conf lines 401-421, firebase.json lines 38-51). The new nginx.conf carries six. My requests on 2 December 2026: https://mavensflytravel.com/mavensfly-umrah-packages 404, https://mavensflytravel.com/28-days-umrah-packages 404, https://mavensflytravel.com/ramadan-umrah-package 404, https://mavensflytravel.com/saudi-airline-promo-2026 404, https://mavensflytravel.com/promo/saudi-promo-tickets 404. The comment above the first two in the old file says they were added because Search Console reported them on 16 November 2026 ('GSC 2026-11-16: two more legacy slugs'); I could not check Search Console myself. The nginx.conf comment says the promo rule was removed on purpose together with the promo pages, but no replacement destination was given. Related: A13-14 found further old addresses in a web index (see the solution).
  - `console:docker/nginx.conf:420` — "location = /mavensfly-umrah-packages { return 301 https://mavensflytravel.com/umrah-packages$is_args$args; }"
  - `console:docker/nginx.conf:417` — "# GSC 2026-11-16: two more legacy slugs, both 404 today with a clear"
- **5. Current condition:** Four addresses that used to forward visitors to a live page now show the 404 page.
- **6. Why it is a problem:** Two of them were added only two weeks earlier because Google was still requesting them, according to the project's own notes. Any link, bookmark or search result that still uses these addresses now lands on an error page and whatever value those links carried is lost.
- **7. Recommended solution:** Add four lines to the same lookup as A07-04 (the first three tested on a private copy): ~^/mavensfly-umrah-packages/?$ /umrah-packages; ~^/28-days-umrah-packages/?$ /umrah-packages; ~^/ramadan-umrah-package/?$ /ramadan-umrah-packages-2027; and, once the owner names the destination, ~^/saudi-airline-promo-2026/?$ and ~^/promo/saudi-promo-tickets/?$ to that page (suggested: /flights). With Search Console access, export the 'Not found (404)' list and add a redirect for any other old address that has a clear equivalent. Agent 13 (A13-14) found two more old addresses that a web index still lists and that return 404: add ~^/umrah-packagesdetails/?$ /umrah-packages; to the same lookup, and send /donate-and-apply-umrah-for-free wherever the owner decides. A13-14 also points out that /mavensfly was an About page, so its target should be /about rather than /tours; I agree. (Same mechanism as the tested lines; these three were not run separately.)
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** People arriving from old links reach a selling page instead of an error.
- **10. Expected technical or SEO benefit:** Restores redirect coverage to what the previous platform had; recovers any link value still attached to those URLs.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Three redirects are restored on the fix branch. The two old promotion addresses still need a destination from the owner. The console-built campaign pages under /promo/ are a separate finding (M-158).
- **Source:** A07-05

### M-062 — Six old-site addresses return 'Page not found' with no redirect: two a web index still lists and four country visa pages

- **1. Issue:** Six old-site addresses return 'Page not found' with no redirect: two a web index still lists and four country visa pages
- **2. Affected page or component:** Old addresses /umrah-packagesdetails, /donate-and-apply-umrah-for-free and /mavensfly; the redirect list in nginx.conf
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13); Google Search & Indexing (Agent 12)
- **4. Actual evidence:** Live check with curl (2 and 3 Dec 2026): https://mavensflytravel.com/umrah-packagesdetails → 404; https://mavensflytravel.com/donate-and-apply-umrah-for-free → 404; https://mavensflytravel.com/mavensfly → 301 to /tours (nginx.conf line 60); /about-mavensfly → 301 to /about. The specialist's web searches on 2 Dec 2026 for the business name and phone number, in a general web index that is not Google, returned mavensflytravel.com pages with old titles and addresses, including the two that now give 404 and /mavensfly titled 'About MavensFly'. This was not reproduced by the reviewer, and another specialist's brand searches the same day (A02-08) did not show the website at all. Neither 404 address is mentioned in the source of either repository. What Google itself still lists is not measured: that needs Search Console.
  - `site:nginx.conf:60` — "rewrite ^/mavensfly$ /tours permanent;"
- **5. Current condition:** Two addresses from the previous website return 'Page not found'. If a search engine still lists them, a person who clicks one lands on a dead page. How often that happens is not measured.
- **6. Why it is a problem:** A name search is made by people who have already heard of the business — the warmest visitors there are. A 'Page not found' at that moment looks like a business that has closed or moved.
- **7. Recommended solution:** Add two permanent redirects in nginx.conf, written as absolute https:// returns: /umrah-packagesdetails → /umrah-packages, and /donate-and-apply-umrah-for-free → /umrah-packages unless the owner says the free-Umrah programme still runs, in which case it needs its own page. Leave /mavensfly → /tours as it is until Search Console or the owner shows what the old page was: both the old and the new server configuration send it to /tours on purpose, and the only sign that it was an About page is one search-result title. Then check the 'Not found' report in Search Console for other old addresses.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** People who search for the business by name always land on a working page.
- **10. Expected technical or SEO benefit:** Old indexed URLs pass their value to live pages instead of returning 404.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 3, small repairs)
- **Independent re-check:** 1 confirmed with corrections; 1 added by the skeptic (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Different addresses from M-061 and not in batch 1. The owner says whether the free-Umrah programme behind one of them still runs. Title corrected after the skeptic's re-check: the two missing addresses are confirmed; that a customer searching the business name on Google sees them was not reproduced. Added on re-check (A12-92): /visas/oman, /visas/vietnam, /visas/cambodia and /visas/sri-lanka were live on the old site and are on neither redirect list. Same cause and same fix as the two addresses already here: add them to the redirect list.
- **Merged from:** A13-14 (Local SEO & Google Business): Two old-site addresses that a web index still lists return 'Page not found' on the live site; A12-92 (Google Search & Indexing): Four country visa addresses the old site served now return 'Page not found' and are on neither old-address redirect list

### M-063 — The company logo address in the hidden business data of all 167 pages returns 404

- **1. Issue:** The company logo address in the hidden business data of all 167 pages returns 404
- **2. Affected page or component:** TravelAgency structured data on all 167 real pages
- **3. Responsible specialist:** Technical SEO (Agent 07)
- **4. Actual evidence:** Every real page declares "logo": "https://mavensflytravel.com/logo.png" (grep counts 167 files). The site folder has no logo.png at its root; the logo lives at /assets/logo.png. My request on 2 December 2026: https://mavensflytravel.com/logo.png returned 404 with the HTML error page; the local copy does the same. The old storefront kept the file at that address (web/logo.png, 1200 x 443 pixels, in this repository), so it was lost in the move. Related: A13-06 reports the same broken logo address from the local-listing side.
  - `site:index.html:51` — ""logo": "https://mavensflytravel.com/logo.png","
- **5. Current condition:** The hidden business description on every page tells search engines the logo is at an address that does not exist.
- **6. Why it is a problem:** Google uses that field to choose the logo it shows beside the business name in search results and the knowledge panel. A broken address means it cannot use the one the business chose.
- **7. Recommended solution:** Copy the logo to the site root as logo.png (the 1200 x 443 file from web/logo.png in this repository, or assets/logo.png). No page needs editing and nothing visible changes. Alternatively change the 167 values to https://mavensflytravel.com/assets/logo.png.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The right logo can appear next to the business in Google results.
- **10. Expected technical or SEO benefit:** Fixes a broken image reference in the Organization markup on every page with one file.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Fixed on its own; the other gaps in the same data block are M-070.
- **Source:** A07-09

### M-064 — On 64 pages, including the home page, the share-preview tags print '&amp;' instead of '&'

- **1. Issue:** On 64 pages, including the home page, the share-preview tags print '&amp;' instead of '&'
- **2. Affected page or component:** Open Graph and Twitter tags on 64 pages: '&amp;amp;' on 63 (title on 30, description on 30, both on 3: home, /hotels, /package/thailand-tour) and '&amp;quot;' in the title tags of /guides/makkah-hotel-distance-explained; list in INVENTORY.md lines 301-364. Also the visible breadcrumb line of /umrah-packages/short-umrah-packages
- **3. Responsible specialist:** Technical SEO (Agent 07)
- **4. Actual evidence:** index.html line 26: the og:title is written with '&amp;amp;' where the normal page title on line 20 correctly has '&amp;'. The ampersand was escaped twice. After a standard HTML parser decodes the tag once, the value is 'MavensFly — Umrah Packages, Tours &amp; Visas from Pakistan', which is what a link-preview reader receives. INVENTORY.md line 299 counts 64 pages with this fault. The <title> and meta description used by Google are not affected. I did not view the preview inside WhatsApp or Facebook themselves.
  - `site:index.html:26` — "<meta property="og:title" content="MavensFly — Umrah Packages, Tours &amp;amp; Visas from Pakistan">"
  - `evidence:INVENTORY.md:299` — "## Pages whose meta tags contain double-escaped entities (e.g. `&amp;amp;`) (64)"
- **5. Current condition:** When someone pastes the home page link into WhatsApp, Facebook or X, the preview card is built from a title that reads 'Tours &amp; Visas' with the code showing.
- **6. Why it is a problem:** Most enquiries happen on WhatsApp, where links to the site are shared all day. A preview with stray code looks careless at the exact moment a customer decides whether to tap.
- **7. Recommended solution:** In the og:title, og:description, twitter:title and twitter:description tags of the 64 listed pages replace every '&amp;amp;' with '&amp;', and on /guides/makkah-hotel-distance-explained replace '&amp;quot;' with '&quot;' in og:title and twitter:title. Fix the same '&amp;amp;' in the breadcrumb line of /umrah-packages/short-umrah-packages, where visitors see it. Then check that no '&amp;' followed by a letter or '#' and a semicolon remains in any meta tag (grep for '&amp;[a-z#0-9]+;'), and re-check one page with Facebook's Sharing Debugger.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Clean, professional link previews in WhatsApp and social apps.
- **10. Expected technical or SEO benefit:** Social meta tags match the page title and description exactly.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Seen when a page link is pasted into WhatsApp or Facebook. The skeptic found two cases a plain search-and-replace would miss: one page prints '&quot;' in the same way, and one breadcrumb shows '&amp;' to visitors. Check that the branch fix covers both before it goes live.
- **Source:** A07-14

### M-065 — /services and its 8 short rate-card pages repeat the real service pages and sit outside the sitemap and the link structure

- **1. Issue:** /services and its 8 short rate-card pages repeat the real service pages and sit outside the sitemap and the link structure
- **2. Affected page or component:** /services, /services/umrah-packages, /services/ramadan-umrah-2027, /services/visit-visas, /services/flights-group-tickets, /services/hotels, /services/international-tours, /services/umrah-visa-assistance, /services/transport
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08); Technical SEO (Agent 07)
- **4. Actual evidence:** evidence/inventory.json: the 8 child pages have 172–259 words each, are not in sitemap.xml, are linked only from /services, and are open to indexing. Their headings duplicate the real pages: "Umrah packages." (v /umrah-packages), "Ramadan Umrah 2027." (v /ramadan-umrah-packages-2027), "Visit visas.", "Hotels.", "Transport.". Titles are the shortest on the site ("Hotels — MavensFLY", 18 characters). By my comparison of evidence/main_text.json, 49% of the text of /services also appears on the home page, and its description is cut off mid-sentence. These child pages are the only pages that link to /hotels, /transport and /flights. Related findings by colleagues: A07-18 reports the same nine pages. What this report adds: where each child page should redirect and the single price-list page to keep.
  - `site:services/umrah-packages/index.html:20` — "<title>Umrah packages — MavensFLY</title>"
  - `site:services/umrah-packages/index.html:128` — "<h1 style="margin-top:14px" id="svName">Umrah packages.</h1>"
- **5. Current condition:** A second, thinner set of pages exists for every service, under the same names as the real pages.
- **6. Why it is a problem:** Two pages called "Umrah packages" and two called "Ramadan Umrah 2027" make Google choose, and it may choose the 190-word rate card over the full page.
- **7. Recommended solution:** Keep ONE price-list page: /services, retitled "MavensFLY Price List 2027 — Umrah, Visas, Tours, Flights", added to sitemap.xml and the footer, with each row linking to the real page. Permanently redirect the 8 child pages to their real pages (/services/umrah-packages → /umrah-packages, /services/ramadan-umrah-2027 → /ramadan-umrah-packages-2027, /services/visit-visas → /visas, /services/flights-group-tickets → /flights, /services/hotels → /hotels, /services/international-tours → /tours, /services/umrah-visa-assistance → the Umrah-visa page, /services/transport → /transport).
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** One clear "price list" page customers can be sent on WhatsApp; no thin duplicates.
- **10. Expected technical or SEO benefit:** Eight thin duplicate pages removed; their links consolidated onto the real pages.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists, the same recommendation: keep /services as one price list and redirect the 8 sub-pages to the real pages.
- **Merged from:** A08-10 (On-page SEO & Keyword Strategy): /services and its 8 rate-card pages repeat the home page and the real service pages under near-identical headings; A07-18 (Technical SEO): /services and its 8 short sub-pages duplicate the subjects of the main pages and sit outside the sitemap and the link structure

### M-066 — Five pages compete for 'Umrah visa from Pakistan'; the most complete one has no links to it, and two pages disagree about the mahram rule

- **1. Issue:** Five pages compete for 'Umrah visa from Pakistan'; the most complete one has no links to it, and two pages disagree about the mahram rule
- **2. Affected page or component:** /visas/saudi-arabia-umrah, /umrah-visa-assistance, /apply-visa/saudi-arabia-umrah, /services/umrah-visa-assistance, /guides/umrah-visa-requirements-pakistan
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08)
- **4. Actual evidence:** Five page titles aim at the same need (quoted below). In evidence/inventory.json the footer link "Umrah Visas" on all 167 pages plus 48 in-content links go to /visas/saudi-arabia-umrah, which is mainly the application form (486 words, heading "Saudi Arabia — Umrah visa."). The page with the fuller answer — requirements, how to apply, seven questions, 635 words, title "Umrah Visa from Pakistan — Price & Requirements" — is /umrah-visa-assistance, and no page links to it. /umrah-visa-assistance says "For women under 45: mahram details per current policy"; the guide says "Women no longer require a mahram under current Saudi rules". The guide's photo is the Eiffel Tower. Related findings by colleagues: A01-01, A05-01 and A18-03 report that the application form on /visas/saudi-arabia-umrah saves nothing. That form must be fixed before this page is made the single Umrah-visa page.
  - `site:umrah-visa-assistance/index.html:20` — "<title>Umrah Visa from Pakistan — Price &amp; Requirements | MavensFly</title>"
  - `site:visas/saudi-arabia-umrah/index.html:20` — "<title>Saudi Arabia (Umrah) Visa for Pakistanis 2026 | MavensFly</title>"
- **5. Current condition:** The site's link weight goes to the thinner form page; the best answer is unreachable; and a woman reading two pages gets two different answers about travelling without a mahram.
- **6. Why it is a problem:** "Umrah visa price / requirements" is a high-intent search: many people buy the visa alone. Splitting it over five pages weakens all of them, and conflicting religious-travel rules on one site undermine confidence.
- **7. Recommended solution:** Make one page the Umrah-visa page: keep /visas/saudi-arabia-umrah (it already has the links), move in the requirements, "how to apply" and questions from /umrah-visa-assistance, retitle it "Umrah Visa from Pakistan 2027 — Fee, Requirements, Time", then permanently redirect /umrah-visa-assistance and /services/umrah-visa-assistance to it (if Search Console shows /umrah-visa-assistance already earns clicks, do it the other way round). Keep the guide as a documents checklist that links to the visa page. Mark /apply-visa/saudi-arabia-umrah noindex. Owner or a qualified person confirms the current mahram rule and the same sentence is used everywhere.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** One strong page for a product that sells on its own (fees PKR 32,000–55,000), with a consistent answer on the question women ask most.
- **10. Expected technical or SEO benefit:** Consolidates five competing addresses and 215 internal links onto one page whose title and heading match the query.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The disagreement about the mahram rule is the part to correct first, from an official source. Merging pages follows the Umrah visa form fix (M-001). The contradiction itself, with the other unconfirmed Umrah visa rules, is now ruled under M-159.
- **Source:** A08-08

### M-067 — Three Umrah products are spread across ten competing pages; the 5-day and 7-day pages are the same page with one digit changed

- **1. Issue:** Three Umrah products are spread across ten competing pages; the 5-day and 7-day pages are the same page with one digit changed
- **2. Affected page or component:** /package/umrah-economy-15, /package/umrah-executive-10, /package/umrah-vip-7, /umrah-packages/5-days-umrah, /7-days-umrah, /10-days-umrah, /14-days-umrah, /15-days-umrah, /21-days-umrah, /short-umrah-packages, and /ramadan-offer
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08); Technical SEO (Agent 07)
- **4. Actual evidence:** MavensFLY sells three fixed Umrah packages (15, 10 and 8 days). Ten pages target them. Same need, two pages: "15-Day Umrah Package Pakistan from PKR 285,000" (/umrah-packages/15-days-umrah) and "15-Day Economy Umrah Package Pakistan — from PKR 285,000" (/package/umrah-economy-15). The 14-day page exists only for the other way of typing it — it says so itself. evidence/INVENTORY.md near-duplicate list: 5-day v 7-day pages 0.830 identical, 14-day v 15-day 0.520, 10-day v 15-day 0.523. The 5-day and 7-day pages open with the 8-day VIP package at PKR 695,000 because no 5- or 7-day product exists. Contradictions: /umrah-packages/short-umrah-packages says the shortest fixed package is the 10-day Executive and, further down, that the shortest standard package is 8 days; /umrah-packages/21-days-umrah says no fixed 21-day package is published while /ramadan-offer sells "a 21-day package". Search observation, 2 Dec 2026, made with a US-based web search tool — not Google Pakistan and not a rank tracker. For "21 days Umrah package Pakistan" every result I saw was a page showing real 21-day prices (e.g. https://www.trips.pk/umrah/21-days-umrah-package-from-pakistan/, https://www.ilmkidunya.com/umrah-packages/21-days). Related findings by colleagues: A07-13 reports the 5-day and 7-day pages as near-identical. What this report adds: the whole ten-page group, the contradictions and the merge plan.
  - `site:umrah-packages/15-days-umrah/index.html:20` — "<title>15-Day Umrah Package Pakistan from PKR 285,000</title>"
  - `site:package/umrah-economy-15/index.html:20` — "<title>15-Day Economy Umrah Package Pakistan — from PKR 285,000</title>"
- **5. Current condition:** Google has to choose between two or three MavensFLY pages for each duration search; people who search for a cheap 5- or 7-day trip land on the most expensive package; and the site says both that it has and that it does not have a 21-day package.
- **6. Why it is a problem:** Pages competing for one search split whatever authority the site has, and pages that exist only to catch a way of typing a query are what Google calls doorway pages. The contradictions are worse than the duplication: a pilgrim comparing agents notices them.
- **7. Recommended solution:** One page per real product, one page for "short" requests: 1) Keep the three /package/ pages as the product pages; move the price table and questions from the 15-, 14- and 10-day pages into them, then permanently redirect those three addresses. 2) Fold the 5-day and 7-day pages into /umrah-packages/short-umrah-packages and state one consistent fact (shortest fixed package: 8 days / 7 nights VIP; 10-day Executive; 5 and 7 days on request). 3) Owner decides on 21 days: either publish a real 21-day package with a price (and link the 21-day Ramadan offer), or redirect the page to /umrah-packages. Before any redirect, check Search Console and keep whichever address of each pair already gets clicks.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Each duration search lands on one clear page with a price and a booking button; no visitor meets a contradiction.
- **10. Expected technical or SEO benefit:** Ends keyword cannibalisation in the Umrah cluster (ten addresses become five); removes near-duplicate and doorway-style pages.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: the near-identical 5-day and 7-day pages are part of the same overlap and the same remedy (one page per real product, one page for short requests). Any redirect of a live address is the owner's decision.
- **Merged from:** A08-06 (On-page SEO & Keyword Strategy): Three Umrah products are spread across ten competing pages that contradict each other on the shortest package and on 21 days; A07-13 (Technical SEO): The 5-day and 7-day Umrah pages are the same page with one digit changed

### M-068 — Main headings on key pages are slogans or single words, and 32 page descriptions are cut off mid-word

- **1. Issue:** Main headings on key pages are slogans or single words, and 32 page descriptions are cut off mid-word
- **2. Affected page or component:** Headings: /umrah-packages, /contact, /faqs, /guides, 3 Umrah /package pages, 20 /destinations pages, /visas/uae. Titles: all 167 pages (brand ending). Descriptions: 26 guides plus /hajj-packages, /visas, /destinations, /group-tickets, /tours, /info/terms-and-conditions
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08); Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** From evidence/inventory.json. Headings: "Talk to a person, not a form." (/contact), "Questions, answered." (/faqs), "Travel guides." (/guides), "Economy Umrah" / "Executive Umrah" / "VIP Umrah" (package pages — no "package", days or price), one word such as "Dubai." on all 20 destination pages, and "United Arab Emirates visa." on the page whose title says "UAE (Dubai) Visa" — "Dubai" is the word people type. Title endings: "| MavensFly" on 103 pages, "— MavensFLY" on 28, "| MavensFly Travel" on 12, "| MavensFly Travel & Tours" on 5, no brand on 15, brand in another position on 4. Descriptions: 32 end in "…" part-way through a word or phrase (all 26 guides were cut at 153 characters). All 167 pages carry the same keywords tag, which mentions "Baku tour" on every page; Google ignores this tag, so it only adds clutter. Related findings by colleagues: A07-20 and A13-07 report the uneven brand spelling and the keywords line. What this report adds: the headings and the 32 cut-off descriptions, with replacement text for each page in the keyword map. Correction from the independent re-check: As the original, except: the 20 destination pages are headed with the place name only (16 of them a single word such as 'Dubai.'), not one word on all 20.
  - `site:contact/index.html:130` — "<h1 style="margin-top:14px">Talk to a person, not a form.</h1>"
  - `site:faqs/index.html:133` — "<h1 style="margin-top:14px">Questions, answered.</h1>"
- **5. Current condition:** Titles are generally good, but the big heading a visitor sees — and Google weighs — often does not say what the page is. The company name appears in five different forms across search listings.
- **6. Why it is a problem:** The main heading confirms to a visitor arriving from Google that they are in the right place. A slogan does not. Inconsistent brand spelling weakens searches for the company name.
- **7. Recommended solution:** Use the recommended heading and description for each page in the keyword map. Keep the friendly slogans as the line under the heading. For the three Umrah package pages (/package/umrah-economy-15, -executive-10, -vip-7) the heading is written by assets/js/main.js line 125 after the page loads, so also remove that statement (or the script will put 'Economy Umrah' back); the same script behaviour is described in A06-10. The owner picks one brand spelling (see A13-07) and one rule: end the title with the brand when it fits within 60 characters, otherwise leave it off. Rewrite the 32 cut-off descriptions as complete sentences. Remove the keywords tag from the template.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Visitors recognise at once that the page answers their search; the brand looks the same everywhere.
- **10. Expected technical or SEO benefit:** Headings that match titles and queries; consistent site name; complete descriptions that Google is less likely to rewrite.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Accepted with the specialist's own safeguard: keep the friendly slogans as the line under a descriptive heading. The brand spelling in titles is settled under M-054. The content specialist supplies replacement openings for four key pages (Umrah hub, Economy package, visa hub, About) that state the offer, the price and the next step. Accepted as drafts for the owner, using only figures already published; the visa hub's example fees wait for M-048.
- **Merged from:** A08-13 (On-page SEO & Keyword Strategy): Main headings on key pages are slogans or single words, the brand is written five ways in titles, and 32 descriptions are cut off mid-word; A14-05 (Content Strategy & Copywriting): Four more openings can say more: Umrah hub and Economy package show a price but few details; visa hub and About show neither

### M-069 — 24 city pages tell Google there is a separate travel agency called 'MavensFly Travel & Tours - <City>'

- **1. Issue:** 24 city pages tell Google there is a separate travel agency called 'MavensFly Travel & Tours - <City>'
- **2. Affected page or component:** Structured data (hidden business data) on all 12 /travel-agency-in-<city> and all 12 /umrah-packages/<city> pages
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13); Technical SEO (Agent 07)
- **4. Actual evidence:** evidence/inventory.json: 24 pages carry a second TravelAgency block with an id ending '#localbusiness' and the name 'MavensFly Travel & Tours — <City>'. 22 of them (every city except Lahore) have no address; Google's local business documentation (https://developers.google.com/search/docs/appearance/structured-data/local-business, read 2 Dec 2026) lists address and name as the two required fields. The repository's own checker explains the intention: the block has no address 'because there is no office in Multan and claiming one is a false local signal' (tool/seo/check_schema.mjs lines 15–19). The type and the name still describe a travel agency in that city. Not tested in Google's Rich Results Test.
  - `site:travel-agency-in-karachi/index.html:86` — ""@type":"TravelAgency","@id":"https://mavensflytravel.com/travel-agency-in-karachi#localbusiness","name":"MavensFly Travel & Tours — Karachi""
  - `site:umrah-packages/karachi/index.html:86` — ""@id":"https://mavensflytravel.com/umrah-packages/karachi#localbusiness","name":"MavensFly Travel & Tours — Karachi""
- **5. Current condition:** Behind each city page, hidden data describes a travel-agency business named after that city, as a child of the Lahore company.
- **6. Why it is a problem:** TravelAgency is a kind of local business. Declaring eleven more of them, named after cities with no office, is the data version of a fake branch. Google asks that this data be a true picture of the business; misleading data can cost the site its enhanced search results, and it contradicts the one honest sentence on the page.
- **7. Recommended solution:** On the 22 non-Lahore pages replace the block with a Service: service type 'Umrah packages' (or 'Travel agency services'), provider pointing at the main agency (the block whose id ends '/#agency') and areaServed set to the city. That says the true thing: a service offered to Karachi by a Lahore agency. On the two Lahore pages delete the extra block; the main agency block already is the Lahore business. Nothing a visitor sees changes.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The site stops describing branches that do not exist, which protects it if a customer or a competitor reports it.
- **10. Expected technical or SEO benefit:** One business entity instead of 25, and no local-business blocks missing a required field.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists propose the same replacement (a Service offered to that city by the Lahore agency). Invisible; can go ahead of the owner's decision on the city pages (M-022).
- **Merged from:** A13-03 (Local SEO & Google Business): 24 city pages tell Google there is a separate travel agency called 'MavensFly Travel & Tours — <City>'; A07-11 (Technical SEO): 22 city pages declare a separate local travel agency for a city where the site says there is no office

### M-070 — The main business data given to Google lacks the map point, opening hours, a photo and a map link

- **1. Issue:** The main business data given to Google lacks the map point, opening hours, a photo and a map link
- **2. Affected page or component:** The TravelAgency structured data block on 167 pages (every real page except the 404 page)
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** evidence/inventory.json: one identical TravelAgency block is on 167 pages. It holds name, alternateName, slogan, url, logo, telephone, areaServed 'PK', address, sameAs (3 social profiles) and makesOffer (3 services). It does not hold geo (map coordinates), openingHoursSpecification, hasMap, image, priceRange, email or legalName. The logo address is wrong: $ curl -s -o /dev/null -w '%{http_code}' https://mavensflytravel.com/logo.png returned 404 on 2 Dec 2026; the real file is https://mavensflytravel.com/assets/logo.png (200). Google's local business documentation (read 2 Dec 2026) recommends geo with at least 5 decimal places, openingHoursSpecification, priceRange, telephone and url.
  - `site:index.html:51` — ""logo": "https://mavensflytravel.com/logo.png","
  - `site:index.html:53` — ""areaServed": "PK","
- **5. Current condition:** Google is told the name, address, phone and three social profiles. It is not told where the office is on the map, when it is open or what it looks like, and the logo it is pointed to does not exist.
- **6. Why it is a problem:** This block is how the website confirms to Google the same facts the Google profile shows. The more of them match — map point, hours, photo — the more confidently Google ties the site to the profile. A broken logo link means Google cannot show the logo beside the business name.
- **7. Recommended solution:** Change the block field by field. FIX NOW, nothing visible changes: logo → https://mavensflytravel.com/assets/logo.png; add image → the office photo(s); areaServed → Country 'Pakistan' instead of the bare code 'PK'; add paymentAccepted 'Bank transfer, Cash' and currenciesAccepted 'PKR' (the site already says both). ADD WHEN THE OWNER SUPPLIES THE FACT: geo → latitude and longitude copied from the office's Google Maps pin, 5 or more decimals (do not guess); hasMap → the profile's Maps link; openingHoursSpecification → the real days and hours (leave out if appointment only); email → a business email; legalName → the registered company name; name → the one public name chosen in A13-07; foundingDate → only once the year is settled (A13-15); sameAs → add the Google Maps profile link and any other real profile. KEEP: address, telephone, url, makesOffer. NEVER ADD: star ratings or reviews of your own business — Google does not accept them on a company's own site, and the repository's checker already blocks it.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** A fuller, correct business card for Google, at no cost and with nothing changing on screen.
- **10. Expected technical or SEO benefit:** A valid logo, plus the recommended local-business fields (geo, hours, image) that are missing today.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The broken logo link in the same report is already fixed (M-063). The rest needs facts from the owner (map pin, hours: M-072) before it can be added; nothing visible changes.
- **Source:** A13-06

### M-071 — No map, no 'get directions' link, no landmarks and no parking note anywhere on the site

- **1. Issue:** No map, no 'get directions' link, no landmarks and no parking note anywhere on the site
- **2. Affected page or component:** /contact, the footer address on 168 pages, the home page 'Visit us' block, /about, /travel-agency-in-lahore
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** grep over every HTML and JS file for maps.google, google.com/maps, goo.gl, g.page, geo coordinates, 'directions' and 'parking': no map and no map link in any file (the only iframe is the analytics one). Rendered check on the local copy at phone width (scratch script dom_check.cjs): /contact, /, /about and /travel-agency-in-lahore have 0 map links and 0 embedded maps; the address is plain text that cannot be tapped. The old storefront did have it: its contact screen and footer opened the office in the phone's map app (lib/features/contact/contact_screen.dart line 153, lib/core/widgets/footer.dart line 218). /contact has 190 words (evidence/INVENTORY.md line 620). Directions exist only on /travel-agency-in-lahore, in one sentence. One office photo (assets/office.jpg, an indoor corridor with a standing banner) is reused on 10 pages; there is no photo of the building, the entrance, the signboard or the staff.
  - `site:contact/index.html:140` — "<div class="row"><b>Address</b><span>3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Rd, Township Block 1 Sector B1, Lahore 54770</span></div>"
  - `console:lib/features/contact/contact_screen.dart:153` — "onTap: () => openExternal(AppConstants.mapsUrl),"
- **5. Current condition:** The address is printed as text. A customer on a phone cannot tap it to open Maps, sees no map, and is told nothing about which entrance, lift or floor to use, what is nearby, or where to park.
- **6. Why it is a problem:** The site's own promise is 'A Lahore office you can walk into', with cash payment at the office. A third-floor office is hard to find from a line of text, and the old storefront let a visitor open the office in a map app with one tap; that was lost in the move to the static site. A visible map link, the same address as the Google profile and real photos also help customers (and anyone checking the listing) see that the office is real. How much weight Google itself gives to a map link on the website is not documented and was not measured.
- **7. Recommended solution:** On /contact, the home 'Visit us' block, the footer and /travel-agency-in-lahore: (1) make the address a 'Get directions' link to the business's own Google Maps listing — the owner copies the 'Share' link from the profile; until then use a Maps search link for the name and address, as the old storefront did; (2) add a small map picture that opens Maps when tapped (a picture, not an embedded live map, so the page stays fast); (3) add three short lines: the nearest landmarks, which entrance and lift to take to the 3rd floor, and where to park — the owner supplies these; (4) add 4–6 real photos: the building from the road, the entrance and signboard, the reception desk, the team. Show the design to the owner before it goes live.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Customers who want to pay cash or meet the team can find the office in one tap; fewer 'where exactly are you?' calls.
- **10. Expected technical or SEO benefit:** Gives Google on-page confirmation of the location and gives the contact page real content (it has 190 words today).
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed, relabelled (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from High: the address is printed correctly and most enquiries end on WhatsApp or a call. A 'Get directions' link is small and worth doing with M-072.
- **Source:** A13-04

### M-072 — Opening hours are stated nowhere, and the site contradicts itself: 'walk into', 'by appointment', '24/7'

- **1. Issue:** Opening hours are stated nowhere, and the site contradicts itself: 'walk into', 'by appointment', '24/7'
- **2. Affected page or component:** Home page, /contact, /travel-agency-in-lahore, 12 city pages, 19 /apply-visa pages, 3 /book pages, /about, structured data
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** grep over all HTML and JS for opening, office or working hours, weekday names and am/pm times: no opening hours anywhere, and none in the structured data. What the site does say: 'A Lahore office you can walk into.' (index.html line 281); 'Visit the office, call, or send an enquiry' (contact/index.html line 131); 'Visits are by appointment' (travel-agency-in-lahore/index.html lines 170 and 202); '24/7 human support' on 22 pages (19 /apply-visa and 3 /book); '24/7 Personal Support' on /about (line 152); 'Real consultants on WhatsApp, seven days a week' on the 12 /travel-agency-in-<city> pages.
  - `site:index.html:281` — "<h2>A Lahore office you can walk into.</h2>"
  - `site:travel-agency-in-lahore/index.html:170` — "Visits are by appointment — message us first so a consultant is free when you arrive."
- **5. Current condition:** A customer cannot tell when the office is open or when a person will answer. One page invites them to walk in, another says appointment only, and others promise a human at any hour.
- **6. Why it is a problem:** People travel across Lahore to pay cash. If they arrive at a closed door they do not come back. Google's profile needs real hours too — or none at all if visits are strictly by appointment — and the website and the profile must say the same thing. '24/7 human support' is a promise that will be tested at 3 a.m. by a pilgrim with a problem in Makkah.
- **7. Recommended solution:** The owner decides the real pattern: office days and hours for walk-ins (or appointment only), and the hours when WhatsApp is really answered. Then say it once, in the same words, on /contact, in the footer, on the Lahore page, on the Google profile and in the structured data. Replace '24/7' and 'walk into' with whatever is true. I have not suggested any hours because I do not know them.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** No wasted trips to a closed office and no broken promise about round-the-clock support.
- **10. Expected technical or SEO benefit:** Website, structured data and Google profile carry identical hours — one of the facts Google compares.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The owner decides the real pattern; the specialist rightly suggested no hours. The '24/7' claim is also under M-013.
- **Source:** A13-05

### M-073 — The Google profile text the owner was told to paste says 'licensed' and '15+ countries'; both conflict with the website

- **1. Issue:** The Google profile text the owner was told to paste says 'licensed' and '15+ countries'; both conflict with the website
- **2. Affected page or component:** docs/OWNER-TODO.md Task 2 (text for the Google profile); possibly the live Google profile
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** docs/OWNER-TODO.md line 136 gives the text to paste into the Google profile. It begins 'MavensFly Travel & Tours is a licensed Lahore-based travel agency' and says 'visit-visa assistance for 15+ countries'. The project's own rule allows only the status 'Government Registered': 'no licence number, no department, no "licensed" claim — those need the real DTS number' (lib/core/constants/app_constants.dart lines 7–10). The website says 19 countries (evidence/INVENTORY.md line 164: 'Visit Visas from Pakistan — 19 Countries'). Whether this text is on the live profile today: not seen.
  - `console:docs/OWNER-TODO.md:136` — "MavensFly Travel & Tours is a licensed Lahore-based travel agency serving pilgrims and travellers across Pakistan."
  - `console:docs/OWNER-TODO.md:136` — "visit-visa assistance for 15+ countries"
- **5. Current condition:** If the owner followed the instructions, the Google profile makes a claim ('licensed') that the website was deliberately stopped from making, and gives a different number of visa countries.
- **6. Why it is a problem:** A profile description is public, and it is what Google may quote. 'Licensed' without a licence number is the claim the project's own compliance note warns about, and facts that differ between the profile and the site make both look careless.
- **7. Recommended solution:** Correct the text in docs/OWNER-TODO.md and on the live profile: replace 'licensed' with the wording the site uses ('Government Registered') until a licence number can be shown beside it, and '15+ countries' with '19 countries'. Keep the rest. If a DTS licence number exists, show the number itself on the site and on the profile.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The Google profile says only what the business can prove, and matches the website.
- **10. Expected technical or SEO benefit:** Consistent facts between the profile and the site; an unsupported claim is removed from a public listing.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The text is in this repository's owner instructions; whether it was pasted into the live Google profile is not known (M-021).
- **Source:** A13-11

### M-074 — Two logo files weigh 129 KB to draw a 111x44 px logo, on every page, and are fetched before the banner photo

- **1. Issue:** Two logo files weigh 129 KB to draw a 111x44 px logo, on every page, and are fetched before the banner photo
- **2. Affected page or component:** /assets/logo.png and /assets/logo-white.png, used on all 168 pages (header and footer)
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** inventory.json assets: logo.png 60,494 bytes (568x225), logo-white.png 68,589 bytes (1200x438). SWEEP.md: shown at 111x44 and 110x40 on a phone (141x56 in the desktop header). Lighthouse (live) "Properly size images" on /: logo-white.png 97% wasted, logo.png 88% wasted. On /package/umrah-economy-15 the two logos are 129 KB of a 458 KB page and both are requested before the hero photo. Re-exported in the scratch folder at three times the displayed size: logo 17 KB (340x134 WebP), white logo 11 KB (330x120 lossless WebP), 28 KB together.
  - `evidence:SWEEP.md:224` — "- `/assets/logo.png`: file 568x225, shown 111x44 on a 390px screen (168 pages, e.g. `/`)"
  - `evidence:SWEEP.md:225` — "- `/assets/logo-white.png`: file 1200x438, shown 110x40 on a 390px screen (168 pages, e.g. `/`)"
- **5. Current condition:** The header logo is a 568 px wide PNG and the footer logo a 1200 px wide PNG. Both are downloaded in full on every page, including the footer one that sits several screens down.
- **6. Why it is a problem:** On an inner page the two logos are more than a quarter of everything downloaded, and they travel ahead of the banner photo on a slow connection.
- **7. Recommended solution:** Replace both with right-sized files: best an SVG from the designer (a few KB, sharp at any size); otherwise a 340 px wide WebP or PNG for the header and a 330 px one for the footer. Add width and height attributes, and loading="lazy" on the footer logo. Check a before/after screenshot of the header.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** About 100 KB less mobile data on every page view and a faster first screen on every page, for a change nobody can see.
- **10. Expected technical or SEO benefit:** Cuts 129 KB to under 30 KB on all 168 pages; removes the two largest non-hero requests from the critical window.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Partly fixed, live since 4 December 2026 (release 4, design round 2 S1): the two logo files are lossless WebP copies, 71 KB together instead of 129 KB, at the same pixel size as before (568 and 1200 px wide, for a logo shown about 111 px wide on phones and 141 px on wider screens); right-sized logo files are still to do
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Can be done alone with right-sized files; the proper logo family is M-089.
- **Source:** A06-04

### M-075 — Fonts come through a Google stylesheet that blocks first paint on all 168 pages

- **1. Issue:** Fonts come through a Google stylesheet that blocks first paint on all 168 pages
- **2. Affected page or component:** All 168 pages (<head> lines 38-40)
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** Every page loads https://fonts.googleapis.com/css2?... as a render-blocking stylesheet from a third-party server, then two font files from fonts.gstatic.com (Montserrat 35.5 KB, Nunito 39.2 KB, 75 KB together). Lighthouse (live, phone, 28 runs) estimates the Google stylesheet costs 758-918 ms of render blocking (median 794 ms) under simulated slow 4G. font-display=swap and both preconnect hints are present, which is good. The stylesheet itself is served with cache-control "private, max-age=86400", so it is fetched again every day. I tested self-hosting on scratch copies. With the two fonts preloaded, LCP got worse under applied slow-4G throttling (2.6 to 3.8 s on /, 2.7 to 3.5 s on /umrah-packages) because 75 KB of fonts then competes with the banner photo. Lantern-simulated runs of the same copies showed first paint moving from 2.8 to 0.9 s on /.
  - `site:index.html:40` — "<link href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;500;600;700;800&display=swap" rel="stylesheet">"
  - `evidence:LIGHTHOUSE.md:67` — "- performance: Render blocking requests (Est savings of 1,110 ms)"
- **5. Current condition:** Before anything can be painted the phone must open a connection to fonts.googleapis.com and download a 13 KB stylesheet (1.2 KB compressed), then open another connection to fonts.gstatic.com for the fonts.
- **6. Why it is a problem:** Two extra servers must be contacted on every first visit, and a third party sits in the critical path of every page. On a slow connection that is most of a second before the first paint.
- **7. Recommended solution:** Copy the two Latin woff2 files into /assets/fonts/ (both fonts are open-licensed), add two @font-face rules with font-display:swap at the top of site.css, and delete the three Google lines from the <head> of every page. Do not add <link rel="preload"> for the fonts: in my test that slowed the banner photo. Give woff2 the long cache lifetime of A06-08.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** First text appears sooner on slow connections and the site no longer depends on Google's font servers being reachable from the visitor's network.
- **10. Expected technical or SEO benefit:** Removes one render-blocking third-party request and two third-party connections from every page; fonts become cacheable for a year instead of the stylesheet expiring daily.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Same two typefaces, now served by the site itself.
- **Source:** A06-07

### M-076 — Scripts, styles and pictures are cached briefly under fixed names: returning visitors reload them, yet a change can take 24 hours to arrive

- **1. Issue:** Scripts, styles and pictures are cached briefly under fixed names: returning visitors reload them, yet a change can take 24 hours to arrive
- **2. Affected page or component:** nginx.conf cache rules; all files under /assets, /icons, manifest.json
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06); Technical Architecture & System (Agent 05)
- **4. Actual evidence:** nginx.conf sends images with max-age=3600 and CSS/JS with max-age=86400; no file name carries a version. Live responses show images at max-age=14400 (4 hours) and CSS/JS at 86400. LIVE.md static assets table: of the 14 photo and logo files, 8 were REVALIDATED and 6 were MISS at Cloudflare, none HIT; live.json shows those requests took 407-524 ms to first byte after the TLS handshake against 39-84 ms for files that were HIT. My own sample on 2 December 2026 ($ curl -s -D - https://mavensflytravel.com/assets/kaaba-hero.jpg, twice): HIT with 117 ms first byte from one Cloudflare location, then REVALIDATED with 514 ms from another. live.json: 206 of 207 files carry the same Last-Modified, Sat 28 Nov 2026 01:22:09 GMT, the deploy time (kaaba-hero.jpg last changed in git on 21 Nov), so every deploy changes the ETag of every file and a returning browser downloads unchanged pictures again. manifest.json is requested on every page with no-cache (DYNAMIC). Lighthouse (live) "Use efficient cache lifetimes" flags 9 to 22 files per page.
  - `site:nginx.conf:66` — "add_header Cache-Control "public, max-age=3600" always;"
  - `site:nginx.conf:19` — "#   images 1h; CSS/JS 1 day and NOT immutable — the files are not"
- **5. Current condition:** A visitor who returns the next day (common when comparing Umrah packages over several days) has every picture, the stylesheet and the scripts re-checked or re-downloaded. With few visitors per hour, Cloudflare's own copy of each picture is usually stale too, so even first-time visitors wait for the origin server.
- **6. Why it is a problem:** The photos never change between deploys, yet they are treated as if they might change every hour. That adds a server round trip to the banner photo for most visitors and wastes mobile data on repeat visits.
- **7. Recommended solution:** Give every asset a version in its address (for example /assets/css/site.css?v=20261202 and kaaba-hero.v2.webp; the HTML is never cached so it always points at the current version), then serve /assets and /icons with Cache-Control "public, max-age=31536000, immutable". Add json and woff2 to the cached types. Until versioning exists, raise images to 30 days: they are replaced only by uploading a new file name.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Repeat visits open almost instantly and use almost no data; first visits stop paying an extra half second per picture when Cloudflare's copy has gone stale.
- **10. Expected technical or SEO benefit:** Edge and browser cache hit rate for static files approaches 100%; removes conditional requests and the 400-500 ms origin revalidation measured on the hero image.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked; 1 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Speed and architecture specialists describe the two sides of one cause (no version in file names); one fix, versioned names with a long cache. Caching whole pages at Cloudflare is a separate, lower-priority idea (M-126).
- **Merged from:** A06-08 (Pre-rendering, SSR & Frontend Performance): Browser and Cloudflare caches are short and reset on every deploy; in the live check no photo or logo was served from Cloudflare's cache; A05-14 (Technical Architecture & System): Scripts and styles are cached for a day under fixed names, so a change can take up to 24 hours to reach every visitor

### M-077 — On the 10 package pages the price bar covers the bottom navigation on phones and leaves a blank strip at the end of the page

- **1. Issue:** On the 10 package pages the price bar covers the bottom navigation on phones and leaves a blank strip at the end of the page
- **2. Affected page or component:** /package/ (3 Umrah packages and 7 tours) on phones
- **3. Responsible specialist:** UI/UX (Agent 03)
- **4. Actual evidence:** Local measurement (scratchpad/agents/03/t01_nav.cjs, logs/t01_nav.log) on /package/umrah-economy-15 at 390×844: bottom navigation top = 775, height 69, layer 90; price bar top = 769, height 75, layer 95. A tap at the centre of each of the five navigation buttons lands on the price bar. The page reserves 150 px at the bottom, so about 75 px of empty space follows the footer. evidence/SWEEP.md: fixed bars cover 26% of the screen on package pages against 17% elsewhere. Screenshots: scratchpad/agents/03/shots/proof-14-price-bar-covers-bottom-navigation.jpg, scratchpad/agents/03/shots/m-package-bottom.jpg, scratchpad/shots/package__umrah-economy-15--mobile-fold.jpg.
  - `site:assets/css/site.css:335` — ".sticky-price{display:none;position:fixed;left:0;right:0;bottom:0;z-index:95;background:#fff;border-top:1px solid var(--line);padding:10px 16px calc(10px + env("
  - `site:assets/css/site.css:184` — ".tabbar{display:none;position:fixed;left:0;right:0;bottom:0;z-index:90;background:#fff;border-top:1px solid var(--line);padding:6px 8px calc(6px + env(safe-area"
- **5. Current condition:** On package pages the Home / Packages / Enquire / Track / Contact bar is covered. The spacing in the code shows both bars were meant to be visible.
- **6. Why it is a problem:** Navigation that vanishes on the pages where people decide is disorienting, and the blank strip at the bottom looks unfinished.
- **7. Recommended solution:** Choose one: stack the price bar above the navigation bar, or deliberately hide the navigation bar on package pages and reduce the bottom space. Either way give the price bar two buttons: 'WhatsApp' and 'Book'.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Package pages keep a clear way to act and a way to move on.
- **10. Expected technical or SEO benefit:** No overlapping fixed layers; correct bottom padding.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single measured report.
- **Source:** A03-14

### M-078 — Booking form becomes wider than the phone screen from the Documents step: 26 px too wide on a 360 px phone, 66 px on a 320 px phone

- **1. Issue:** Booking form becomes wider than the phone screen from the Documents step: 26 px too wide on a 360 px phone, 66 px on a 320 px phone
- **2. Affected page or component:** /book/ (3 pages) steps 2 and 3; /apply-visa/ step 2 and 'Bank transfer now' on 320 px phones
- **3. Responsible specialist:** UI/UX (Agent 03)
- **4. Actual evidence:** Local measurements (scratchpad/agents/03/t03_overflow.cjs, logs/t03_overflow.log): from step 2 the form is a fixed 370 px wide whatever the screen: page width 394 px on a 390 px phone (4 px over), 386 px on 360 px (26 px over), 386 px on 320 px (66 px over). The visa form overflows by 34 px at 320 px. Cause: the file-chooser control has a natural width of 286 px and the grid cell around it is not allowed to shrink. evidence/SWEEP.md reports no overflow because it measured each page as it loads (step 1). 360 px is the most common phone width in Pakistan in StatCounter's list (see A03-11). Screenshot: scratchpad/agents/03/shots/proof-13-documents-step-wider-than-360px-screen.jpg (360 px phone: the right edge of the form is cut off).
  - `site:assets/css/site.css:461` — ".book-layout{display:grid;grid-template-columns:1fr;gap:24px;align-items:start}"
  - `site:assets/css/site.css:371` — ".upload input[type="file"]{font:inherit;font-size:14px;min-height:44px}"
- **5. Current condition:** On common Android phones the documents and payment steps are cut off at the right edge and the page can be dragged sideways.
- **6. Why it is a problem:** A form that slides sideways looks broken in the step where you ask for a passport and a payment receipt.
- **7. Recommended solution:** Let the form shrink (min-width:0 on the grid children, max-width:100% on the file control). Better: replace the browser's file control with a full-width 'Take a photo or choose a file' button that shows the chosen file name underneath.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The booking form fits every phone.
- **10. Expected technical or SEO benefit:** No horizontal overflow in any wizard step from 320 px upwards.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 4 December 2026 (release 4, design round 2 C6): measured in Chromium, the booking form no longer becomes wider than the screen (before: 66 px too wide at 320 px, 26 px at 360 px, 4 px at 390 px; now 0), and no page scrolls sideways at any width checked from 320 px; not yet tried on a real phone
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single measured report; a layout fix on the form the business depends on.
- **Source:** A03-13

### M-079 — Every text box and drop-down uses 15 px text, the size at which iPhones zoom the page in when a field is tapped

- **1. Issue:** Every text box and drop-down uses 15 px text, the size at which iPhones zoom the page in when a field is tapped
- **2. Affected page or component:** All form fields: the Enquire panel on 168 pages and the forms on 33 pages (19 visa applications, 3 bookings, home, contact, track, plan, flights, hotels, group tickets, transport, Umrah visa, account, package search)
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Local measurement, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/widths.json ('controls' list, read with an3.py): all 48 distinct fields on the site (inputs, drop-downs, text areas) render at 15 px on a phone; none is 16 px or larger. The size is set in the stylesheet and, on most forms, again inline on each field. iPhone Safari enlarges the page when a focused field's text is under 16 px and often leaves it enlarged; this is long-standing Safari behaviour and was not observed here because no iPhone was available. StatCounter, read 2 Dec 2026 (https://gs.statcounter.com/os-market-share/mobile/pakistan): iOS was 9.58% of mobile browsing in Pakistan in November 2026, Android 90.38%.
  - `site:assets/css/site.css:357` — ".wstep select,.wstep textarea{width:100%;min-height:48px;border:1.5px solid var(--line);border-radius:12px;padding:10px 14px;font:inherit;font-size:15px"
  - `site:assets/css/site.css:202` — ".sheet .field select{width:100%;height:52px;border:1.5px solid var(--line);border-radius:10px;padding:0 12px;font:inherit;font-size:15px"
- **5. Current condition:** On an iPhone, tapping the WhatsApp-number box (or any other field) is expected to zoom the page in, pushing part of the form off the side; the visitor then has to pinch back out before going on.
- **6. Why it is a problem:** Roughly one phone visitor in ten in Pakistan is on an iPhone, and iPhone owners are likely to be over-represented among buyers of VIP and Executive packages (that last point is an assumption, not a measurement). The zoom happens on the first field of every form.
- **7. Recommended solution:** Set form fields to 16 px on phones with one rule: @media (max-width:900px){input,select,textarea{font-size:16px !important}} — the '!important' is needed because many fields carry the 15 px inline. Text inside the boxes becomes 1 px larger; nothing moves. Confirm on one iPhone before and after.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Forms stay still when tapped on iPhones; fewer abandoned first fields.
- **10. Expected technical or SEO benefit:** One CSS rule; also slightly improves legibility of typed numbers on Android.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Partly fixed, live since 4 December 2026 (release 4, design round 2 C6): text boxes and drop-downs are 16 px up to 900 px wide, the size at which iPhones are known not to zoom (not tried on an iPhone), except the visa forms' duration list, which stays 15 px because at 16 px the price's last digit was cut on some visa forms where 15 px shows it; on 10 of the 19 visa forms the price in that list is cut on narrow phones even at 15 px, an older problem
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The 15 px size is measured; the zoom itself is expected iPhone behaviour and was not seen on a real device (M-083). One-pixel change.
- **Source:** A16-04

### M-080 — More than half of everything tappable on a phone is under the 44 px finger size, and the smallest text on every page is 10 to 12 px

- **1. Issue:** More than half of everything tappable on a phone is under the 44 px finger size, and the smallest text on every page is 10 to 12 px
- **2. Affected page or component:** Footer (all 168 pages), top bar (168), text links inside paragraphs (62 pages), package-length links (39 pages), small-print links (42 pages)
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Local measurement of all 168 pages at 360x800, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/widths.json (grouped with an2.py): 5,141 tappable items, 2,760 under 44 px on their short side, 295 under 24 px. evidence/SWEEP.md has the same picture at 390 px (home page: 66 targets, 34 under 44 px, 11 under 24 px). By component: footer links 37 px tall (2,016 = 12 on each page); top-bar phone number 100x29 px in 12 px text (168); links inside sentences such as 'Plan my trip on WhatsApp →' 18-21 px tall (157 on 62 pages, all under 24 px); the 'Need a different length? 5 days · 7 days · 14 days…' links 42x35 px (137 on 39 pages); small-print links such as 'Egypt visa for Pakistanis' 18 px tall (50 on 42 pages); phone-number links in contact rows 19 px tall (27 on 15 pages); 'Apply on WhatsApp →' text links 19 px tall (21 on 8 pages); tour names in tables 20 px tall (13 on 10 pages; A03-21 covers the home page table). What passes: menu button 48x48, bottom-bar items 56 px, Enquire button 60 px, all buttons 48 px, all form fields 48-52 px, Copy buttons 72x44, filter chips 44 px.
  - `site:assets/css/site.css:178` — ".foot-grid a{display:block;color:var(--foot-muted);text-decoration:none;font-size:14px;padding:6px 0;min-height:36px}"
  - `site:assets/css/site.css:51` — ".topbar a{color:#fff;text-decoration:none;font-weight:600;padding:4px 0}"
- **5. Current condition:** The big buttons are easy to hit. The phone number at the top of every page, the 12 footer links and most WhatsApp links written inside sentences are small strips that a thumb often misses or mis-taps.
- **6. Why it is a problem:** The phone number and the in-text WhatsApp links are enquiry routes. 44 px is Apple's stated minimum and 48 px is Google's; 24 px is the accessibility floor (WCAG 2.2). Of the 295 items under 24 px, 242 are links inside a line of text, which that rule exempts; 53 stand alone (phone numbers in contact rows, tour names in tables, small-print links) and fail it.
- **7. Recommended solution:** Four small changes: (1) footer links to min-height 44 px; (2) top-bar phone number to 14 px text with 12 px padding above and below, so the strip is 44 px; (3) give links that stand alone at the end of a paragraph ('Plan my trip on WhatsApp →', 'Apply on WhatsApp →') their own line with 12 px vertical padding, or turn them into outline buttons; (4) package-length links to 44 px high chips. Leave ordinary links in running text as they are — those are exempt.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Fewer missed taps on the phone number and WhatsApp links; the footer becomes comfortable to use.
- **10. Expected technical or SEO benefit:** Meets the 24 px accessibility minimum on every stand-alone control and the 44 px guideline on the ones that matter most.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Partly fixed, live since 4 December 2026 (release 4, design round 2 C6 and C2): on phones and tablets the top-bar phone number, breadcrumb links, service-card links and stand-alone text links have finger areas of at least 44 px (C6), and so do the Umrah lengths on /umrah-packages (C2's new page). Not yet measured again: how many tappable things are still under 44 px; the 10 to 12 px text was not part of this change
- **Independent re-check:** 2 not yet re-checked (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: the small tap targets and the small text are the same elements (top-bar phone number, bottom-bar labels, footer links) and one pass fixes both.
- **Merged from:** A16-06 (Mobile & Responsive): More than half of everything tappable on a phone is under the 44 px finger size: footer links, top-bar phone number, links inside text; A16-09 (Mobile & Responsive): Smallest text on every phone page: 'Enquire' at 10 px, bottom-bar labels and 'Government Registered' at 11 px, phone number at 12 px

### M-081 — Price tables on Flights, Hotels and Transport run off the side of a phone with no sign that they slide; the price column is the one cut off

- **1. Issue:** Price tables on Flights, Hotels and Transport run off the side of a phone with no sign that they slide; the price column is the one cut off
- **2. Affected page or component:** /flights, /hotels (2 tables), /transport, /umrah-cost-from-pakistan at 360 px; 14 more pages at 320 px. The home page table is A03-21
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Local measurement, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/widths.json ('scrollers' list): at 360 px the Flights table is 560 px wide in a 328 px box, so 232 px is hidden: the whole 'Return' fare column and more than half of the 'One-way' column (it spans x = 263-413 in a 328 px box); the two Hotels tables hide 35 and 18 px, so the 'Indicative PKR / night' heading reads 'INDICATI…' and the right edge of the price figures is under the screen edge; Transport hides 36 px; Umrah cost 6 px. At 412 px Flights still hides 196 px. At 320 px a further 14 pages (the 12 Umrah city pages, /services and the Ramadan 2027 page) have tables 5-18 px wider than their box, and the Umrah cost table hides 46 px. There is no fade, arrow or 'swipe' hint. The accessibility run in evidence/SWEEP.md flags the scrolling box on 3 pages as not reachable by keyboard. Screenshots: /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/hotels-360-table.png, flights-360-table.png.
  - `site:assets/css/site.css:452` — ".table-scroll .fee-table{min-width:560px}"
  - `site:assets/css/site.css:453` — ".fee-table{display:block;overflow-x:auto;max-width:100%;-webkit-overflow-scrolling:touch}"
- **5. Current condition:** The tables do slide sideways, which is better than breaking the page, but nothing tells the visitor so. On Hotels the right edge of the price column is cut by the screen edge; on Flights the return fare is not visible at all and the one-way fare is cut in half.
- **6. Why it is a problem:** The price is the reason the visitor opened the table. A cut-off figure reads as a wrong figure.
- **7. Recommended solution:** For the three-column tables (Hotels, Transport, Umrah cost, city pages): on phones reduce cell padding from 14 to 8 px and table text from 15 to 14 px so they fit 320 px without sliding. For the four-column Flights table and the home tour table: show each row as a small card on phones (airline, route, one-way, return on separate lines), as A03-21 proposes for the home page. Where a table must still slide, add a right-edge fade and make the box focusable (tabindex=0).
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Prices are readable at a glance on the pages built to quote them.
- **10. Expected technical or SEO benefit:** Removes hidden content and one 'serious' accessibility failure on 3 pages.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The home page's tours table is the same problem with its own proposal (M-082).
- **Source:** A16-08

### M-082 — Home page shows the seven tours as a table wider than the phone: the price column is off-screen

- **1. Issue:** Home page shows the seven tours as a table wider than the phone: the price column is off-screen
- **2. Affected page or component:** Home page 'International tours' section on phones (the home page's only direct links to the tour pages); same table style on /flights and two other pages
- **3. Responsible specialist:** UI/UX (Agent 03); Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Local measurement (scratchpad/agents/03/t13_misc.cjs, logs/t13_misc.log) at 390 px: the table is 560 px wide inside a 342 px box; the 'Price per person' column sits at x = 439–584, off the 390 px screen. There is no hint that the table scrolls sideways. Each tour name is a 20 px-tall text link, against 48 px for the site's own buttons. The automated accessibility run flags the scrolling box as not reachable by keyboard on 3 pages. Screenshot: scratchpad/agents/03/shots/proof-21-tour-prices-off-screen.jpg.
  - `site:assets/css/site.css:452` — ".table-scroll .fee-table{min-width:560px}"
  - `site:index.html:262` — "<tr><td><a href="/package/baku-tour" style="font-weight:700;color:var(--ink500)">Azerbaijan Tour Package</a></td><td>5 days / 4 nights</td><td class="num">from PKR 240,000</td></tr>"
- **5. Current condition:** On a phone the home page shows tour names and half a 'Duration' column. The prices are hidden unless the visitor happens to swipe the table.
- **6. Why it is a problem:** Price is the first thing a tour buyer looks for. Hiding it, and offering thin text links as the only way in, undersells seven products.
- **7. Recommended solution:** On phones show each tour as a row or card: name, days, 'from PKR …', the whole row tappable and at least 48 px tall. Add 'See all tours →' to the Tours page.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Tour prices are visible on the home page and tours are easy to open.
- **10. Expected technical or SEO benefit:** No sideways-scrolling region; passes the keyboard-access check.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 2, approval pack B4)
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists measured the same 560 px table. The proposal built shows each tour as one tappable row with its price; the photo-card version one specialist prefers depends on new photographs (M-087).
- **Merged from:** A03-21 (UI/UX): Home page tour list is a table wider than the phone: the price column is off-screen and the tour links are 20 px tall; A04-10 (Creative Director & Visual Design): Home page shows the seven tours as a plain table; on a phone the price column is off-screen

### M-083 — Four things could only be judged on real phones: keyboard over the forms, camera uploads, iPhone zoom, and the home-screen install

- **1. Issue:** Four things could only be judged on real phones: keyboard over the forms, camera uploads, iPhone zoom, and the home-screen install
- **2. Affected page or component:** Booking and visa forms, Enquire panel, 'Get the app' — on the owner's own Android phone and one iPhone
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** All measurements in this report come from Chromium emulating phone screens on the local copy (/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/widths.cjs, interact.cjs, steps.cjs, forms.cjs). That tool cannot show an on-screen keyboard, open a phone camera, reproduce iPhone Safari's zoom, or add an icon to a home screen. No Google Analytics is connected, so the real mix of phones, screen sizes and landscape use among MavensFLY's own visitors is unknown; the national figures quoted are StatCounter's for Pakistan, November 2026, read on 2 Dec 2026.
- **5. Current condition:** Four mobile behaviours are reported from code and emulation rather than from a device in the hand.
- **6. Why it is a problem:** Each is at a money step: typing the WhatsApp number, photographing a passport, and the first screen after installing.
- **7. Recommended solution:** A 15-minute check the owner or a staff member can do, on the live site, WITHOUT pressing any final Submit button: (1) Android phone, /book/umrah-economy-15: tap the WhatsApp-number box — is the box still visible above the keyboard, and can you reach 'Continue' without closing the keyboard? (2) Same form, step 2: tap 'Choose file' — is 'Camera' offered, and is a normal camera photo accepted (see A03-08 for the 600 KB limit)? (3) Any iPhone, /contact: tap the phone box — does the page zoom in (A16-04)? (4) iPhone and Android: follow 'Get the app', open the icon — is the top of the page clear of the clock and battery (A16-12), and what appears in aeroplane mode (A16-07)? Send back four screenshots. Separately, connecting analytics (A18-01) will show the real phone sizes.
- **8. Priority:** Medium — Needs information from the owner
- **9. Expected business benefit:** Confirms or clears four suspected faults on the exact phones customers use.
- **10. Expected technical or SEO benefit:** Turns two recommendations (A16-12, A16-13) and one expected behaviour (A16-04) into verified facts.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: None
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** A 15-minute check for the owner or a staff member, without pressing any final Submit button.
- **Source:** A16-16

### M-084 — The phone bottom bar offers 'Track' but no one-tap WhatsApp or Call, and the phone number is 12 px and scrolls away

- **1. Issue:** The phone bottom bar offers 'Track' but no one-tap WhatsApp or Call, and the phone number is 12 px and scrolls away
- **2. Affected page or component:** Bottom tab bar and top bar on all pages at phone width
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Playwright on the local copy at 390x844 (agents/15/t11_chrome.cjs): the bottom bar holds Home, Packages, Enquire (opens the sheet), Track and Contact. The top bar's phone link is 12 px text in a 102x29 px tap area and is not fixed, so it leaves the screen on scroll; the fixed header then shows only the logo and menu. The stylesheet hides the top bar's WhatsApp link below 640 px and the header 'Enquire' button below 900 px. The menu lists Track before WhatsApp, and 'Install the app' above it.
  - `site:index.html:461` — "<a href="/track" data-tab="track">"
  - `site:assets/css/site.css:235` — ".topbar a[href*="wa.me"]{display:none}"
- **5. Current condition:** Once a phone visitor scrolls, the always-visible choices are Home, Packages, Enquire, Track and Contact. Track is for people who have already booked. Reaching WhatsApp takes three taps through the sheet, or two through the menu to an empty chat. There is no Call button.
- **6. Why it is a problem:** Most enquiries for this business end in a WhatsApp chat or a phone call. Neither is one tap away on a phone, while a place in the bar is spent on a tool for existing customers.
- **7. Recommended solution:** Test replacing the Track tab with a WhatsApp tab that opens a chat with a message naming the current page, and make the phone number in the top bar larger or add a Call item. Keep Track in the menu and footer. This is a visible change and needs the owner's approval of screenshots.
- **8. Priority:** Medium — Recommendation
- **9. Expected business benefit:** WhatsApp and phone are one tap away on every page, at any scroll position.
- **10. Expected technical or SEO benefit:** A single WhatsApp entry point that carries the page name.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** A recommendation to test, not a fault: the bar works. Not accepted as a straight replacement; try it only with before-and-after screenshots.
- **Source:** A15-21

### M-085 — Footer text touches the left edge of the screen on phones and tablets on all 168 pages

- **1. Issue:** Footer text touches the left edge of the screen on phones and tablets on all 168 pages
- **2. Affected page or component:** Footer link columns on all 168 pages
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04); UI/UX (Agent 03)
- **4. Actual evidence:** Measured on the local copy (measure.cjs, measure.json): at 390 px the footer logo, text and links start at x = 0, hard against the edge of the screen, while the copyright line below starts at 24 px and page content starts at 24 px. At 1440 px the footer columns start at 140 px while the page content and the copyright line start at 164 px. Visible in my screenshots sheets2/home--mobile-4.jpg and sheets2/package__umrah-economy-15--mobile-2.jpg (footer links cut flush to the left).
  - `site:assets/css/site.css:175` — ".foot-grid{display:grid;grid-template-columns:5fr 2fr 2fr 3fr;gap:40px;padding:64px 0 48px}"
  - `site:assets/css/site.css:30` — ".container{max-width:var(--wrap);margin:0 auto;padding:0 24px}"
- **5. Current condition:** The footer block carries two style names. The second one sets its side padding to zero, cancelling the 24 px gutter that every other block on the page has.
- **6. Why it is a problem:** Text glued to the edge of a phone screen looks broken. It is at the bottom of every page, where people look for the phone number and address.
- **7. Recommended solution:** Change the footer rule to keep the side gutter: padding:64px 24px 48px (20 px on phones if the new spacing scale is adopted). While there, lay the three link lists out as two columns on phones so the footer is one screen instead of two.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The footer looks deliberate and lines up with the rest of the page on every device.
- **10. Expected technical or SEO benefit:** One-line stylesheet fix that corrects all 168 pages.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 2: the new footer keeps at least 16 px clear of both screen edges at every width)
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists measured the same missing side padding; a one-rule fix.
- **Merged from:** A04-05 (Creative Director & Visual Design): Footer text touches the left edge of the screen on phones and is out of line with the page on desktop, on all 168 pages; A03-20 (UI/UX): Footer text touches the left edge of the screen on phones and tablets on every page (no side padding)

### M-086 — Text laid over the banner photographs falls below readable contrast on many pages, and a small blue label cannot be read on 40

- **1. Issue:** Text laid over the banner photographs falls below readable contrast on many pages, and a small blue label cannot be read on 40
- **2. Affected page or component:** The hero (photo banner) at the top of all 167 real pages; worst on pages using the aeroplane-wing photo (UK, US, Canada, China, Egypt, Malaysia, Singapore, Azerbaijan visas; 8 destination pages; /flights; /group-tickets) and pages with long text or a pale photo (/hajj-packages, /transport, /contact, /travel-agency-in-lahore)
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Measured on every page of the local copy (contrast_all.cjs: the hero is photographed with its text hidden, then each text block's colour is compared with every pixel behind it). Phones (390 px): the intro paragraph has at least 20% of its area under 4.5 to 1 on 27 of 167 pages; the fact pills on 49 of 153 pages (13 pages over half the pill); the breadcrumb on 23 pages; the 'Live URL' label on 75 pages. Desktop (1440 px): the paragraph on 29 pages, the breadcrumb on 70 pages, and the headline itself has 10% or more of its area under the 3 to 1 minimum for large text on 27 pages. Examples to look at: visas__united-kingdom--mobile-fold.jpg (white text over bright cloud), hajj-packages--mobile-fold.jpg (a full screen of small white text over a crowd), hotels--mobile-fold.jpg.
  - `site:assets/css/site.css:70` — "rgba(16,39,72,.72) 48%,rgba(0,69,119,.30) 100%)}"
  - `site:assets/css/site.css:273` — ".page-hero .hero-scrim{background:linear-gradient(100deg,rgba(5,16,31,.88) 0%,rgba(16,39,72,.72) 48%,rgba(0,69,119,.30) 100%)}"
- **5. Current condition:** Every page opens with white text laid over a photograph. One dark tint is laid over the photo, strong on the left (88%) and fading to 30% on the right. On a phone the text runs the full width, so the right-hand part of every line sits on the lightly tinted part. The photos are high-detail (thousands of white-robed pilgrims, bright clouds), so the background under the text changes from dark to light every few pixels.
- **6. Why it is a problem:** Text that is hard to read looks cheap and is skipped. This is the first thing every visitor sees on every page. Premium travel brands either keep text off the busy part of a photograph or put it on a solid panel.
- **7. Recommended solution:** Change the hero template once, for all pages. Phone: show the photograph clean in a band about 220-240 px tall with no text on it, then the label, headline, one sentence and buttons on a solid navy panel (#102748) directly below. Desktop: text in the left half on a navy panel that fades into the photo on the right, so no word sits on the crowd or the clouds. Fact pills get a solid dark fill (rgba(5,16,31,.72)) instead of 8% white. Remove the 'Live URL' label (already reported as A08-11). Acceptance test: re-run the same measurement and every hero text block must be at or above its minimum across 100% of its area. Owner approves screenshots of five templates (home, Umrah packages, a package, a visa page, a guide) first.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Every page opens cleanly and reads easily in sunlight on a mid-range phone; the photographs look better too because nothing is printed over them.
- **10. Expected technical or SEO benefit:** Removes contrast failures in the hero on all templates with one template change; gives a measurable acceptance test.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed, relabelled; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: both are text colour against the banner photo. The label is a one-line colour fix that can go first. Downgraded from High: the dark tint is strong on the left of each banner, where most text starts, and the home page is already answered by M-026; the new banner template is a design change to approve, not an emergency.
- **Merged from:** A04-03 (Creative Director & Visual Design): Hero text sits directly on busy photographs: parts of paragraphs, fact pills and breadcrumbs fall below readable contrast on many pages; A04-02 (Creative Director & Visual Design): Small blue section label over dark hero photos cannot be read on 40 pages

### M-087 — Twelve stock photos carry 168 pages and some show the wrong place: Paris on the Umrah-visa guide, Istanbul on the Baku pages

- **1. Issue:** Twelve stock photos carry 168 pages and some show the wrong place: Paris on the Umrah-visa guide, Istanbul on the Baku pages
- **2. Affected page or component:** 7 /package tour pages, 20 /destinations pages, 20 /visas pages, several guides
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08); Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** evidence/inventory.json: the photos used in page content across the whole site come from 12 files: flight-wing.jpg appears on 68 pages, hotel-resort.jpg on 47, visa-paris.jpg on 43, tour-istanbul.jpg on 23. Examples: the 4 Countries tour (Sri Lanka, Thailand, Indonesia, Malaysia) and the Umrah-visa requirements guide show the Eiffel Tower; the Baku tour and the Baku guide show Galata Tower in Istanbul (described on the guide only as "Travel — representative photo"); the Dubai, Thailand and Maldives tours share one "Beach resort pool at sunset" photo; the Germany, Italy and Spain visa pages show Paris. The photos are honestly labelled "representative photo", which should be kept. Correction from the independent re-check: The photos used in page content across the whole site come from 12 files: flight-wing.jpg is on 50 pages (used 68 times), hotel-resort.jpg on 29 pages (47 times), visa-paris.jpg on 42 pages (43 times), tour-istanbul.jpg on 13 pages (23 times). The examples that follow in the original evidence are correct.
  - `site:package/4-countries-tour/index.html:135` — "<img src="/assets/visa-paris.jpg" alt="The Eiffel Tower in Paris — representative photo""
  - `site:package/baku-tour/index.html:135` — "<img src="/assets/tour-istanbul.jpg" alt="Galata Tower, Istanbul — representative photo""
- **5. Current condition:** A customer looking at a PKR 240,000 Baku tour sees Istanbul; a pilgrim reading about the Umrah visa sees the Eiffel Tower.
- **6. Why it is a problem:** The picture is the first thing judged on a tour page. A photo of the wrong country suggests a template, not a tour the agency has run. It also means the pages cannot appear in image searches for their own destination.
- **7. Recommended solution:** Add one genuine, licensed photo for each destination sold (Baku, Dubai, Istanbul/Cappadocia, Kuala Lumpur, Bangkok/Phuket, Maldives, plus one each for the four-country tour) and use the Kaaba or Madinah photos on Umrah-visa pages. Name files and write the picture description for the place shown (e.g. baku-flame-towers.jpg, "Flame Towers, Baku"). Where the agency has its own group photos, use them and say so. Keep the honest "representative photo" label on stock images.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Tour pages look like real trips to the place being sold.
- **10. Expected technical or SEO benefit:** Relevant images and descriptions support the page topic and make image-search visibility possible.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Search and design specialists counted the same 12 files. Rated Medium and High: ruled Medium overall, with the wrong-place pictures to be corrected first. A 40-image library is a direction, not a requirement; licensed or the business's own photographs only.
- **Merged from:** A08-12 (On-page SEO & Keyword Strategy): Tour, visa and guide pages show photos of other places: Paris on the Asia tour and the Umrah-visa guide, Istanbul on the Baku pages; A04-06 (Creative Director & Visual Design): Twelve photos (eleven stock, one of the office) carry 168 pages: four open 120 pages, and every desktop banner is enlarged, six of them 2.5 to 3.4 times

### M-088 — The only photo of the real business is washed out, with the office sign cut in half on five pages; the founder has no photograph

- **1. Issue:** The only photo of the real business is washed out, with the office sign cut in half on five pages; the founder has no photograph
- **2. Affected page or component:** office.jpg on 10 pages: home ('Visit us'), /about, /contact, /travel-agency-in-lahore, /plan, /services, /services/umrah-visa-assistance, /news, /account, /info/payment-methods; it is the hero banner on 5 of them
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04); Branding & Corporate Identity (Agent 02)
- **4. Actual evidence:** evidence/sweep.json lists office.jpg on those 10 pages, as the first-screen banner on 5. I opened the file (1100 x 688; sheets3/photos-2.jpg): the ceiling lights and the left half of the room are bleached to white, the colours are oversaturated and the roll-up banner is cut off at the bottom. In info__payment-methods--mobile-fold.jpg the banner is cropped at the right edge so the first screen reads 'Global Trav' / 'Visas & Um' beside the headline. This is a visual judgement from looking at the file, not a measurement.
  - `site:info/payment-methods/index.html:126` — "<img src="/assets/office.jpg" alt="The MavensFLY office in Lahore""
  - `site:index.html:375` — "<img src="/assets/office.jpg" alt="The MavensFLY office in Lahore">"
- **5. Current condition:** The office photograph is the site's only evidence of a real place and real people, and the site's own message is 'A Lahore office you can walk into'. The picture shows an empty corridor in harsh light, and it is also used as a background texture behind headlines where its printed sign collides with the page text.
- **6. Why it is a problem:** For a Pakistani family about to send several hundred thousand rupees by bank transfer, the office and the people in it are the strongest proof there is. A poor photo of it does more harm than no photo.
- **7. Recommended solution:** Owner to supply a short, planned photo set (a good phone in daylight is enough): 1 the building entrance with the sign, 2 the reception with a staff member, 3 a customer being served at a desk (with consent), 4 the founder's portrait, 5 the registration certificate on the wall, 6 a wide shot of the office. Landscape, at least 2400 px wide, lights on, no flash, straight verticals. Use them on the home 'Visit us' block, /contact, /about and /travel-agency-in-lahore. Stop using the office picture as a darkened banner behind headlines; policy, sign-in and news pages get a plain navy header with no photo.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Real, well-lit photos of the office and team are the cheapest trust signal available and support every other claim on the site.
- **10. Expected technical or SEO benefit:** Removes a low-quality image from five first screens; plain headers on utility pages load faster.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** The defect and the brand opportunity ask for the same thing: a short, planned set of real photographs supplied by the owner, with consent from anyone shown.
- **Merged from:** A04-07 (Creative Director & Visual Design): The only photo of the real business is washed out, and as a banner on five pages its office sign is cut in half; A02-12 (Branding & Corporate Identity): Opportunity: make the real people and office the brand: founder's photo, signboard, certificate, the team who answer WhatsApp

### M-089 — One logo drawing serves every size: its second line is 5 px tall on phones and the browser-tab icon is a fragment of the plane

- **1. Issue:** One logo drawing serves every size: its second line is 5 px tall on phones and the browser-tab icon is a fragment of the plane
- **2. Affected page or component:** assets/logo.png, assets/logo-white.png, favicon.png, favicon.ico, icons/Icon-192.png, Icon-512.png, Icon-maskable-192.png, Icon-maskable-512.png; header and footer on all 168 pages
- **3. Responsible specialist:** Branding & Corporate Identity (Agent 02)
- **4. Actual evidence:** Files measured with ImageMagick, 3 Dec 2026. assets/logo.png is 568 x 225 px; assets/logo-white.png is 1200 x 438 px with 4 px of margin; the console holds a 1200 x 443 original (web/logo.png). The navy file is a cut-out with a pale outline left round the letters: invisible on white, a visible halo on navy, a tint or a photo. No vector logo exists in either repository. favicon.png is 32 x 32: the aeroplane and part of its trail on a white square, no letter; favicon.ico is the same file (A07-20). The four app icons are the whole two-line logo shrunk onto a white square: in Icon-512.png the drawing fills about 407 x 149 px, so at a 48 px home-screen icon the whole two-line logo is about 38 x 14 px. The site's bars and the manifest background are navy #102748; every icon is white. 'Get the app' is offered on all 168 pages. The phone header shows the logo 44 px tall (site.css line 239); the second line 'TRAVEL AND TOURS' is then about 5 layout units tall, which is 10 to 15 real pixels on a phone screen: small but readable (rendered at pixel densities 2 and 3 on the local copy). The blurred second line in home--mobile-fold.jpg is an effect of that screenshot's low resolution.
  - `site:index.html:102` — "<img src="/assets/logo.png" alt="MavensFLY Travel &amp; Tours" height="56">"
  - `site:index.html:12` — "<link rel="icon" type="image/png" href="/favicon.png">"
- **5. Current condition:** The company has one logo layout, the wide two-line one, used for everything from a 16 px browser tab to the share card. It looks good at large sizes and is readable in the phone header. The browser-tab icon and the home-screen icon do not say MavensFLY.
- **6. Why it is a problem:** Most customers meet the brand at small sizes: a browser tab, a WhatsApp link preview, a home screen icon, the phone header. A premium brand is recognisable there. An unreadable strip under the name and an anonymous plane on a white square look unfinished.
- **7. Recommended solution:** Ask the designer for the original vector file (the owner may already have it). From it produce, without redrawing the logo: (1) a square symbol, the plane and trail or an 'MF' monogram in white on navy #102748, for the favicon (48 px and larger, A07-20), the app icons and social profile pictures; (2) a clean export of the navy logo without the halo, and the white one with a margin. A one-line version of the logo for the phone header is optional: the present header is readable, so change it only if the owner prefers the look. Show the owner before and after pictures of a browser tab and a home-screen icon before anything goes live.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The brand is readable and recognisable where customers actually see it: on a phone.
- **10. Expected technical or SEO benefit:** A vector master and correctly sized icons; smaller files than a 1200 px image shown at 110 px.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Accepted as producing sizes from the existing artwork, not a redesign of the logo. Needs the original vector file from the owner.
- **Source:** A02-04

### M-090 — Package page: one photograph for the whole page, itinerary lines cut off with '...', and the price shown five times

- **1. Issue:** Package page: one photograph for the whole page, itinerary lines cut off with '...', and the price shown five times
- **2. Affected page or component:** /package/umrah-economy-15, /package/umrah-executive-10, /package/umrah-vip-7 (the 7 tour package pages also show a single photo)
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Read from the page source and measured on the local copy (extra.cjs) for /package/umrah-economy-15: the page contains one photograph (madinah.jpg, which is also the card photo and appears on 65 pages). Each of the five itinerary rows shows its sentence cut after about six words and ending in '...', for example 'Makkah - prayers at the Haram, guided ...'; tapping the row reveals the same sentence with two or three more words. On a phone 'PKR 285,000' is printed five times (banner pill, summary box, a text link, a second price box near the foot, and the fixed bar at the bottom), and the pair 'Book this package' + 'WhatsApp enquiry' appears twice in addition to the fixed 'Enquire' bar. On desktop the first screen shows two price boxes with the same two buttons (package__umrah-economy-15--desktop-s01.jpg). Correction from the independent re-check: Add: the truncation is produced by assets/js/main.js line 138 (first seven words plus an ellipsis, on every load), not by the page text; the hidden remainder is three to six words.
  - `site:package/umrah-economy-15/index.html:153` — "<span>Makkah — prayers at the Haram, guided …</span></summary><p>Makkah — prayers at the Haram, guided Ziyarat of the holy sites.</p>"
  - `site:package/umrah-economy-15/index.html:147` — "<a class="btn btn-primary" id="dBook" href="/book/umrah-economy-15">Book this package"
- **5. Current condition:** The page a customer reads before committing PKR 285,000 to 695,000 has the structure of a good product page (facts, day plan, included / not included, route, price), but it shows a single stock photo, hides half of each one-line itinerary step behind a tap, and repeats the price box instead of adding information.
- **6. Why it is a problem:** This is the decision page. People buying Umrah want to see where they will stay and what each day holds. Truncating a ten-word sentence looks like a fault, and repeating the price reads as pressure rather than confidence.
- **7. Recommended solution:** Use the layout in A04-17, with two build rules. (1) Fix the itinerary in assets/js/main.js line 138-139 (stop cutting the sentence), not only in the HTML, because the script rebuilds the rows on every load. (2) Do not delete the second price box or any button with an id starting 'd' from the HTML unless main.js lines 131-134 are changed in the same commit: those lines set values on dBook, dQuote, dSideBook, dStickyBook, dWa, dWa2, dSideWa, dSideName and dSidePrice without checking they exist, so a missing one stops that routine with an error on the three Umrah package pages. The safe route is to hide the side card on phones and the summary buttons on desktop with CSS, or to make the script tolerate missing elements first. Test the three Umrah package pages and one tour page after the change, with the browser console open.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The page answers 'what exactly do I get?' with pictures and full text, which is what moves a family from interest to a booking.
- **10. Expected technical or SEO benefit:** Fewer repeated blocks; all itinerary text visible to readers and to search engines without interaction.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** The finding and the designer's proposed layout are one item. Accepted now: full itinerary sentences and one price block. The photo gallery waits for real photographs (M-087); the page's structure works and is kept.
- **Merged from:** A04-12 (Creative Director & Visual Design): Package page: one photograph for the whole page, itinerary lines cut off with '...', and the price shown five times; A04-17 (Creative Director & Visual Design): Proposed package detail page layout, section by section, for phone and desktop

### M-091 — Styling is not on a system: 20 text sizes on a phone and 4,667 inline style attributes in 191 variations across 168 pages

- **1. Issue:** Styling is not on a system: 20 text sizes on a phone and 4,667 inline style attributes in 191 variations across 168 pages
- **2. Affected page or component:** All 168 HTML pages and assets/css/site.css
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04); Branding & Corporate Identity (Agent 02)
- **4. Actual evidence:** Counted in the site folder with grep on 2 Dec 2026: 4,667 style="..." attributes, 191 distinct, on 168 of 168 pages. Whole components exist only as copied inline styles: a pill is written out 100 times in one form and 74 times in another, a form field 74 times, a list card 76 times. The stylesheet uses 35 different spacing values between 1 and 150 px (including 5, 9, 14, 18, 22, 26 and 34 px) and evidence/SWEEP.md shows 11 corner radii rendered (999, 10, 12, 50%, 24, 2, 20, 16, 14, 3, 32 px). The colour variables named 'gold' hold blues.
  - `site:umrah-packages/lahore/index.html:195` — "style="background:rgba(255,255,255,.08);border:1px solid rgba(255,255,255,.25);border-radius:999px;padding:8px 14px;font-size:14px;font-weight:700""
  - `site:contact/index.html:152` — "style="display:block;font-size:14px;font-weight:700;margin-bottom:6px""
- **5. Current condition:** The stylesheet has a sound base (named colours, three shadows, motion timings), but much of what is on screen is styled by hand inside each page. The same pill, field or card is therefore defined in dozens of places with slightly different numbers.
- **6. Why it is a problem:** Any visual improvement the owner approves cannot be applied from one place: it has to be repeated by hand across hundreds of spots, and the ones that are missed are how a site drifts back to looking inconsistent. This is the practical obstacle to every other item in this report.
- **7. Recommended solution:** Before the visual refresh, move every repeated inline style into a named component class (pill, pill-on-dark, field, label, list card, note, fact row) and replace raw numbers with the tokens in A04-14. Leave the 'gold' variable names alone in this step: they are kept on purpose for compatibility with the console (tokens.dart lines 31-33) and are referenced 71 times on the site; rename them by role only if the whole design system is rebuilt and every page is being re-checked anyway. The step must change nothing a visitor can see: prove it with before-and-after screenshots of the 43 key templates.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Approved design changes can be rolled out to every page in one edit, quickly and without misses.
- **10. Expected technical or SEO benefit:** A real component layer: smaller pages, one source of truth for spacing, radius and type, far less risk of drift.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 3 confirmed with corrections; 1 confirmed, relabelled (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Two measured findings, the proposed design system and the mis-named colour variables are one piece of work. Accepted as tidying what exists into named styles with the same navy, blue and typefaces; not accepted as a restyle. Any pixel that moves needs before-and-after screenshots.
- **Merged from:** A04-09 (Creative Director & Visual Design): Component styling is copied into the pages: 4,667 inline style attributes in 191 variations across all 168 pages; A04-08 (Creative Director & Visual Design): Type is not on a scale: 20 text sizes on a phone, the home headline is smaller than inner-page headlines, and 311 form buttons fall back to the device font; A04-14 (Creative Director & Visual Design): Proposed design system: one type scale, colour roles, spacing, corners, shadows, buttons, cards, images, icons and motion, with exact values; A02-10 (Branding & Corporate Identity): The brand blues are stored under the name 'gold' in the site and the console, and PDFs use a fourth blue that is not a brand colour

### M-092 — Lead source is captured on only 26 of 168 pages and never on bookings, so the console cannot say which channel sells

- **1. Issue:** Lead source is captured on only 26 of 168 pages and never on bookings, so the console cannot say which channel sells
- **2. Affected page or component:** 142 pages without mf-attribution.js, including /umrah-packages and all package, visa, city, offer and guide pages
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18); Business Strategy & Model (Agent 01); Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** grep -rl 'mf-attribution.js' over the site: 26 pages (home, 404, /plan, /track, 3 /book, 19 /apply-visa). Local test on http://127.0.0.1:8188 (scratch folder agents/18, scripts/attr_test.js, test T1): landed on /umrah-packages?utm_source=facebook&utm_medium=cpc&utm_campaign=ramadan_test&gclid=TESTCLICK123 and nothing was stored (window.MF undefined). Clicked through to /package/umrah-economy-15: nothing stored. Clicked Book to /book/umrah-economy-15: the first record was created there, with source 'referral', referrerHost = the site's own host, landingPath '/book/umrah-economy-15', campaign tags empty and click id empty. The original logic ignores a referrer from the site itself (attribution.dart lines 197 and 198); the new script has no such check (mf-attribution.js line 103).
  - `site:assets/js/mf-attribution.js:103` — "else if (host) { source = 'referral'; }"
  - `site:assets/js/mf-attribution.js:162` — "try { MF.captureAttribution(); } catch (e) { /* never break the page */ }"
- **5. Current condition:** The visitor's source is recorded only if the first page they open is one of 26. On any other landing page the campaign tags and click id are gone by the time the visitor reaches a page that records, and the record created there names the site itself as the referrer (source 'referral', which the console labels 'Another website'). Today that wrong record reaches only the detail record of trip-planner leads, because the planner sets its own label ('trip-planner') and bookings and visa applications store no source at all (A18-08). It will mislabel every lead as soon as bookings or the service forms start being stamped.
- **6. Why it is a problem:** Adverts and shared links normally point at package, visa, offer or city pages, not the home page. Those are the pages that do not capture the source, so the leads they produce cannot be credited to what brought them.
- **7. Recommended solution:** Load the small attribution script (with mf-config.js, which it needs) on every page, and add the original's own-site check: ignore a referrer whose host equals the site's host. No visible change.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** A lead can be traced to the advert, post or search that started the visit, whichever page the visitor landed on.
- **10. Expected technical or SEO benefit:** First-touch source data becomes complete across all 168 pages and self-referrals disappear from the source report.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections; 1 confirmed; 1 added by the skeptic (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: capture on every page and stamping the source on bookings are done together, as the analytics specialist asks. Rated High twice and Medium once: ruled Medium because the audit could not establish that any advert is running and M-027 comes first. Loading the script everywhere is invisible; stamping bookings is flagged in the code as the owner's decision. The local-search skeptic adds the case that matters for the Google profile: /travel-agency-in-lahore and /contact do not load the source script, so a visitor sent there from the profile has no source at all; a campaign tag on the profile's website link lets those enquiries be counted without any change to the console. The analytics skeptic adds an order: capturing on every page must ship together with the 'do not store an untagged arrival' rule (M-093), or most visitors are locked to 'website' for 30 days.
- **Merged from:** A18-05 (Analytics, Tracking & MarTech): Lead-source capture runs on only 26 of 168 pages: an ad or campaign click landing anywhere else is lost; A01-20 (Business Strategy & Model): Lead source is captured on only 26 of 168 pages and never on bookings, so the console cannot say which channel sells; A18-08 (Analytics, Tracking & MarTech): Bookings and visa applications carry no source: every one shows as 'website booking' in the money report; A13-92 (Local SEO & Google Business): Enquiries that come from the Google profile cannot be told apart from ordinary Google visits, and the Lahore page records no source at all

### M-093 — The new site's lead-source rules differ from the original: ad links with UTM labels but no click id are filed as 'Another website'

- **1. Issue:** The new site's lead-source rules differ from the original: ad links with UTM labels but no click id are filed as 'Another website'
- **2. Affected page or component:** assets/js/mf-attribution.js (the source label stamped on every saved enquiry)
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** Local test on http://127.0.0.1:8188 (scratch folder agents/18, scripts/attr_test.js, tests T2 to T4), landing on the home page: ?utm_source=facebook&utm_medium=cpc gives source 'referral' (original rule: meta-ads); ?utm_source=google&utm_medium=cpc gives 'referral' (original: google-ads); ?utm_source=instagram&utm_medium=social gives 'referral' (original: social-organic); a visit from bing.com or duckduckgo.com gives 'referral' (original: organic search). A first visit with no tags stores source 'website'; a later visit by the same browser with ?gclid= and campaign tags leaves 'website' in place and discards the click id for 30 days (original: an untagged arrival is never stored, so the first advert click is kept). The click id is stored without its type (original stores 'gclid=...'). The trip planner also sets the label to 'trip-planner' and 'pakistan-market' or 'overseas-market' (test E1), so a planner lead's advert can only be read from the detail record.
  - `site:assets/js/mf-attribution.js:101` — "if (SOURCES.indexOf(source) < 0) { source = 'referral'; }"
  - `site:assets/js/mf-attribution.js:86` — "if (existing && existing.at && (now - existing.at) < TTL_MS) { return existing; }"
- **5. Current condition:** The file header says it matches the original logic, but four rules were dropped. A link tagged utm_source=facebook or google with utm_medium=cpc is filed under 'referral' when the address carries no click id; when the click id is present (gclid from Google Ads auto-tagging, fbclid from Meta) the label is right, because the click id is read first. A person who first arrived untagged and clicked an advert within 30 days is filed under 'website', and that click id is discarded.
- **6. Why it is a problem:** The source column in the staff console decides which channel gets the credit, and the rupee totals follow it. Wrong labels move paid results into 'Another website' and 'Website (no ad)', so paid channels look weaker than they are.
- **7. Recommended solution:** Port the four missing rules from lib/core/marketing/attribution.dart: the paid-medium rule and source aliases, the search-engine host list, 'do not store an untagged arrival', and click id stored with its type. Re-run the same test table until the labels match the original. Caution for the owner: Facebook adds fbclid to unpaid links too, so tag paid adverts with utm_medium=cpc or paid to keep paid and unpaid apart.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The Source and Campaign tables in the staff console tell the truth about which channel produced each lead.
- **10. Expected technical or SEO benefit:** One attribution rule set across the old and new code, proven by a repeatable test table.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** A different defect in the same script as M-092; fix in the same change. Title narrowed after the skeptic's test: links carrying Google's or Meta's own click id are filed correctly; only hand-tagged links are not.
- **Source:** A18-06

### M-094 — The same Tag Manager container and the old Google Analytics stream run on the staff console and two old hosts

- **1. Issue:** The same Tag Manager container and the old Google Analytics stream run on the staff console and two old hosts
- **2. Affected page or component:** admin.mavensflytravel.com (staff console and old storefront pages), mavensfly.web.app, mavensfly.firebaseapp.com
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** curl GET on 2 Dec 2026, 23:00 UTC, of https://admin.mavensflytravel.com/umrah-packages, https://admin.mavensflytravel.com/admin, https://mavensfly.web.app/ and https://mavensfly.firebaseapp.com/ : all four pages contain GTM-55QKTLFW; the two admin-host pages also carry the Cloudflare visitor-report script. https://admin.mavensflytravel.com/main.dart.js (4.57 MB, fetched 23:04 UTC) contains the GA4 measurement id set at lib/data/firebase/firebase_bootstrap.dart line 32 and the event names whatsapp_click, phone_call and generate_lead. In the console code the desk's 'New request' window calls submitInquiry, which logs generate_lead (repositories.dart line 129; new_request_dialog.dart line 225; opened from admin_hotel_desk.dart line 2300). evidence/LIVE.md lists these hosts as still answering with HTTP 200.
  - `console:web/index.html:14` — "})(window,document,'script','dataLayer','GTM-55QKTLFW');</script>"
  - `console:lib/data/firebase/firebase_bootstrap.dart:31` — "// GA4 measurement ID — enables Firebase Analytics on web (Google Analytics 4)."
- **5. Current condition:** Whatever still reaches the old Google Analytics property now comes from staff working in the console and from the old hosts, not from the public website. A request typed in by staff at the desk is logged as a generate_lead conversion. When tags are added to the shared container they will fire on these hosts too, and on the admin host page views would be sent twice (once by Tag Manager, once by the app's own analytics).
- **6. Why it is a problem:** Staff activity and old-site traffic would be mixed into the visitor and conversion numbers and make them look better than they are. This is the one place where double counting is a real risk.
- **7. Recommended solution:** In Tag Manager, fire the Google tag and every event tag only when Page Hostname equals mavensflytravel.com (the container already has that built-in variable). In GA4, compare by hostname before trusting any number, and either give the public site its own data stream or exclude the admin host. In the console, stop logging generate_lead for staff-entered requests. In Cloudflare's visitor report, filter by host. Redirecting the old hosts is covered by the architecture and SEO specialists.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Visitor and conversion numbers describe customers only, not staff or leftovers from the old site.
- **10. Expected technical or SEO benefit:** One hostname condition prevents cross-host pollution and double page views before the first tag is published.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Google
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Matters once tags are published (M-027): staff activity would be counted as visitors. Removing the old hosts is M-100.
- **Source:** A18-09

### M-095 — Free visitor and real-visitor speed figures already exist in Cloudflare and nobody has read them; the server's location is unknown

- **1. Issue:** Free visitor and real-visitor speed figures already exist in Cloudflare and nobody has read them; the server's location is unknown
- **2. Affected page or component:** Cloudflare zone for mavensflytravel.com (all proxied hosts, including admin.mavensflytravel.com)
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18); Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** Not in the repository: Cloudflare adds one script line to the live HTML for browsers. curl https://mavensflytravel.com/ with a phone browser user agent on 2 Dec 2026, 23:00 UTC returned 31,686 bytes against 31,319 in the repo; the only difference is a script tag for static.cloudflareinsights.com/beacon.min.js. evidence/lighthouse-raw: in all 34 live lab runs the script loaded and a report was posted to https://mavensflytravel.com/cdn-cgi/rum (HTTP 204). Cloudflare's documentation (developers.cloudflare.com/web-analytics, read 2 Dec 2026) says it reports visits, page views, referrer, country, path, device, browser and Core Web Vitals, does not log query strings (so no campaign tags) and keeps about six months of data.
  - `evidence:LIGHTHOUSE.md:82` — "Cloudflare 10 KB, main thread 25 ms"
- **5. Current condition:** A cookieless visitor counter has been running on the live site all along, switched on from the Cloudflare side. I cannot see its data, and nothing in the project notes mentions it.
- **6. Why it is a problem:** It is the only record of visits since the cutover. It gives a before-number for traffic, top pages, referrers and countries at no cost. It cannot count WhatsApp taps, forms or campaigns, so it does not replace A18-01.
- **7. Recommended solution:** Open the Cloudflare dashboard, Analytics and Logs, Web Analytics. Filter Host = mavensflytravel.com. Note visits, page views, top pages, referrers and countries for the last 30 days and send a screenshot. When reading it, set aside 2 December 2026: at least 34 page loads that day were this audit's own speed tests from a cloud server (evidence/lighthouse-raw shows each one reporting to the Cloudflare counter). Keep it switched on.
- **8. Priority:** Medium — Needs information from the owner
- **9. Expected business benefit:** An immediate, free picture of how many people visit and from where, including the days since the new site went live.
- **10. Expected technical or SEO benefit:** An independent second count to sanity-check Google Analytics once it is connected, plus real-visitor speed data.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Cloudflare
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections; 1 not yet re-checked (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Analytics and speed specialists ask the owner to open the same Cloudflare screen. Every speed figure in this audit is a lab figure until this is read.
- **Merged from:** A18-11 (Analytics, Tracking & MarTech): A free visitor report already runs in Cloudflare: use it as the baseline until Google Analytics is connected; A06-15 (Pre-rendering, SSR & Frontend Performance): Real-visitor speed data exists in Cloudflare but has not been read; the server location is unknown

### M-096 — Nine accounts could not be inspected (Analytics, Tag Manager, Ads, Search Console, Business Profile and others): what to check in each

- **1. Issue:** Nine accounts could not be inspected (Analytics, Tag Manager, Ads, Search Console, Business Profile and others): what to check in each
- **2. Affected page or component:** Google Analytics, Tag Manager, Google Ads, Search Console, Business Profile, Bing Webmaster, Microsoft Clarity, Meta, Cloudflare
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** No account is connected to this audit (BRIEF section 3). Project notes claim live GA4 code (docs/OWNER-TODO.md line 119) and a verified Search Console domain property (docs/SEO-PLAN.md line 18). A DNS lookup on 2 Dec 2026 (https://cloudflare-dns.com/dns-query, TXT records of mavensflytravel.com) found one google-site-verification record and no Bing or Meta verification record. grep over the site found no verification meta tag or file. None of these claims can be confirmed from outside.
  - `console:docs/SEO-PLAN.md:18` — "Google Search Console = a **verified domain property**"
- **5. Current condition:** Access not available for any of the nine. I can say what the website sends (almost nothing) but not what any account has received or how it is set up.
- **6. Why it is a problem:** Three decisions depend on it: reuse or replace the GA4 property, whether adverts are running blind today, and whether Search Console and the Business Profile are owned by an account the owner controls.
- **7. Recommended solution:** Send back: GA4: property and stream ids, a Realtime test from your phone, daily users since 1 November, and key-event counts split by hostname. Tag Manager: who has access, the version history, any unpublished draft. Google Ads and Meta: any live adverts, the pages or WhatsApp number they open, conversion actions, any Pixel. Search Console: owner account, performance export. Business Profile: calls, website clicks, messages and the website link used. Bing: is the site added. Clarity: is there a project. Cloudflare: a Web Analytics screenshot. Staff console: Marketing settings (Pixel or GTM id saved?) and the Source performance table.
- **8. Priority:** Medium — Needs information from the owner
- **9. Expected business benefit:** The measurement plan can be finished without guessing, and ownership of every account is confirmed.
- **10. Expected technical or SEO benefit:** Lets the implementer connect the right property and avoid duplicate or orphaned accounts.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Google
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** A checklist for the owner. The two that matter most have their own findings: M-020 and M-021.
- **Source:** A18-16

### M-097 — The public website sends none of the six standard browser-protection headers

- **1. Issue:** The public website sends none of the six standard browser-protection headers
- **2. Affected page or component:** Every response from mavensflytravel.com (all 168 pages, scripts, images, 404s); nginx.conf in the site repository
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** evidence/LIVE.md, 'Response headers on the home page': strict-transport-security, x-content-type-options, x-frame-options, content-security-policy, referrer-policy and permissions-policy are all absent. I re-read the headers on 2 December 2026 with $ curl -s -o /dev/null -D - https://mavensflytravel.com/book/umrah-economy-15 (saved in scratchpad/agents/17/live-headers.txt): the booking page, which shows the bank accounts, also has none. The site's nginx.conf has only Cache-Control lines. Shown on the local copy (frame_test.cjs, out/frame-test.json, out/framing-current.png): a page on another address loaded /book/umrah-economy-15 inside a frame and the booking form rendered ('Book your Umrah.'). With my recommended config on a private port the same frame was refused. I then loaded 36 page types under the recommended config and ran the menu, the enquiry form, the booking wizard, the visa wizard, the trip planner and the Track lookup: 0 pages blocked anything they need (out/csp-test.json). Nine things that should be blocked were blocked (a script from another host, an inline script, eval, a form posting to another site, a <base> hijack, fonts, images and styles from other hosts: out/csp-probe2.json). Source scan of all 174 HTML files: one inline script (the Tag Manager snippet, identical on 168 pages), no onclick-style handlers, no javascript: links, 4,667 style= attributes. Limit of the test: outside hosts were blocked in my rig, so a real save to the database under the policy was not exercised. Correction from the independent re-check: Change 'one inline script (the Tag Manager snippet, identical on 168 pages)' to: seven distinct inline scripts: the Tag Manager snippet (identical on 168 pages) and a one-line location.replace(...) on each of the six redirect stub pages (4-countries-tour, about-mavensfly, baku-tour-azerbaijan-travel, mavensfly, umrah, visa-assistancewith-mavensfly, line 12 of each index.html). The policy blocks those six; the stubs still redirect through their meta refresh tag.
  - `evidence:LIVE.md:195` — "`strict-transport-security`: **absent**"
  - `evidence:LIVE.md:198` — "`content-security-policy`: **absent**"
- **5. Current condition:** Browsers get no instructions from the site: any other website can show MavensFLY's booking and payment pages inside its own page, nothing limits where scripts may be loaded from, and nothing tells browsers to always use the secure address.
- **6. Why it is a problem:** The booking page shows the bank accounts customers pay into and collects passports and CNICs. Without these headers a fake site can wrap the real pages (customers see the real MavensFLY form inside a scam page), and if any script is ever tampered with, nothing stops it sending customer details elsewhere or changing an account number on screen. These headers are the cheapest protection there is and browsers enforce them for free. Correction from the independent re-check: Replace the second sentence with: Without these headers nothing limits where scripts may be loaded from if a script or the Tag Manager container is ever tampered with, nothing tells browsers to always use the secure address, and another website can show the real pages inside its own. No attack was demonstrated; these are standard low-cost protections that browsers enforce for free.
- **7. Recommended solution:** Use the tested file scratchpad/agents/17/recommended-nginx.conf (full text in my report). It adds, on every response: Strict-Transport-Security "max-age=31536000"; X-Content-Type-Options "nosniff"; X-Frame-Options "SAMEORIGIN"; Referrer-Policy "strict-origin-when-cross-origin"; Permissions-Policy "camera=(), microphone=(), geolocation=(), payment=(), usb=(), browsing-topics=()"; and Content-Security-Policy "default-src 'self'; script-src 'self' 'sha256-VD/1rYPD38bsTnpr/PvOLDptD0DKhHsfGRjD3h1Tjaw=' https://www.googletagmanager.com https://www.gstatic.com; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src 'self' https://fonts.gstatic.com; img-src 'self' https://www.googletagmanager.com https://*.google-analytics.com; connect-src 'self' https://api.mavensflytravel.com https://firestore.googleapis.com https://www.googletagmanager.com https://*.google-analytics.com https://*.google.com; frame-src https://www.googletagmanager.com; frame-ancestors 'self'; base-uri 'self'; form-action 'self'; object-src 'none'; manifest-src 'self'; upgrade-insecure-requests". Important trap: in nginx an add_header inside a location cancels every header set above it, and this file has add_header in its image and CSS/JS locations. So the recommended file chooses Cache-Control with a map and keeps all headers at server level (cache times unchanged). It also sets server_tokens off, absolute_redirect off (fixes A07-04) and returns 404 for /nginx.conf and dot-files (part of A05-13). Roll-out: ship the five simple headers at once. Ship the content policy first as Content-Security-Policy-Report-Only for a week, make one real test booking and watch the browser console, then switch it to enforcing. When a tag is later added in Tag Manager (Meta Pixel, Google Ads), add its host to the policy in the same change. Correction from the independent re-check: Add after the roll-out sentence: the six redirect stub pages each hold a one-line inline script that the policy will block. They keep working through their meta refresh tag, but they will appear in the report-only log. Either delete that script line from the six stubs or accept the log entries; do not add 'unsafe-inline' to script-src for them.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Customers cannot be shown the real payment page inside a fake site, and a tampered script cannot quietly send passports or change bank details.
- **10. Expected technical or SEO benefit:** HSTS, clickjacking protection, MIME sniffing protection and a script allow-list on every response; one header block instead of three.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 1 confirmed, relabelled (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from High: this is hardening, not an open door. Fixed for the public site only; the staff console is M-098.
- **Source:** A17-01

### M-098 — The staff console's own pages are served with no security headers, while other pages on that server get them

- **1. Issue:** The staff console's own pages are served with no security headers, while other pages on that server get them
- **2. Affected page or component:** https://admin.mavensflytravel.com/admin and every other app route (/account, /book/…); docker/nginx.conf in the console repository
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** Read on 2 December 2026 with curl (GET, scratchpad/agents/17/live-headers.txt and live-headers-2.txt): https://admin.mavensflytravel.com/admin returns no strict-transport-security, no x-frame-options, no x-content-type-options, no referrer-policy and no cache-control. On the same host /umrah-packages returns all of them. Cause, read in docker/nginx.conf: the security headers are set once at server level (lines 305-313), but /admin is answered by the block 'location @mf_fallback', which has its own add_header (line 518). In nginx one add_header inside a block cancels all the inherited ones. The comment at lines 498-500 says the block keeps the 'same server-level headers'; the live response shows it does not. The file already knows this trap and repeats the headers by hand in three other blocks (lines 245-251, 444-448, 453-457).
  - `console:docker/nginx.conf:518` — "add_header X-Robots-Tag $robots_tag always;"
  - `console:docker/nginx.conf:313` — "add_header Strict-Transport-Security "max-age=31536000";"
- **5. Current condition:** The page where staff sign in, and the console itself, can be placed inside a frame on any other website and is sent with no caching rule and no secure-address rule. The old public pages on the same server are protected; the part that matters is not.
- **6. Why it is a problem:** The console holds every customer's phone number, passport scan and payment record, so its sign-in page should carry the same protections the old public pages on that server already get. The practical framing risk is limited (current browsers do not share a signed-in session with a page shown inside another site's frame), but the headers were intended and were lost by accident. A missing cache rule on the app shell also means a browser may keep an old copy of the console after a release.
- **7. Recommended solution:** In 'location @mf_fallback' repeat the five server-level lines (Cache-Control "no-cache", X-Content-Type-Options, X-Frame-Options, Referrer-Policy, Strict-Transport-Security) next to the X-Robots-Tag line, exactly as the file already does for /404.html and /logo.png. Add 'always' to the Strict-Transport-Security line so error pages carry it too. Add a line to the existing check script (check_spa_fallback.sh is named in the comments) that fails if /admin answers without X-Frame-Options, so it cannot regress. A content policy for the Flutter console is a separate, larger job; do the headers first.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The door to all customer data gets the same basic protection the public pages on that server already have.
- **10. Expected technical or SEO benefit:** Clickjacking and HSTS protection on /admin; correct no-cache on the app shell so staff always load the current console.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed, relabelled (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Not part of batch 1. Downgraded from High for the same reason as M-097; a few lines in the console's server file.
- **Source:** A17-02

### M-099 — Everything in the site repository is published: the server config file and the staging settings can be downloaded

- **1. Issue:** Everything in the site repository is published: the server config file and the staging settings can be downloaded
- **2. Affected page or component:** MavensflyHTML Dockerfile, .dockerignore, nginx.conf, assets/js/mf-staging-config.js
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** The Dockerfile copies the whole repository into the public web folder and a short ignore list keeps a few files out. evidence/LIVE.md: https://mavensflytravel.com/nginx.conf → 200 (3,541 bytes) and /assets/js/mf-staging-config.js → 200. Line 25 of that staging file holds a staging hostname that contains a server IP address; AWS's public address list (https://ip-ranges.amazonaws.com/ip-ranges.json, read 2 December 2026) places that address in EC2 eu-north-1. The .dockerignore does not list .git; the live site returns 404 for /.git/HEAD today, so the folder is kept out by the hosting platform's build and not by anything in the repository. I did not contact that address.
  - `site:Dockerfile:7` — "COPY . /usr/share/nginx/html"
  - `evidence:LIVE.md:275` — "| `/nginx.conf` | 200 | application/octet-stream | 3541 |"
- **5. Current condition:** The repository's top folder is the public web folder. Files are kept private only if someone remembers to add them to an ignore list. The server configuration is public. The staging settings file is sent to every visitor of 26 production pages and includes a hostname that gives away a server address.
- **6. Why it is a problem:** Any file added to the repository later (notes, a spreadsheet, a backup) is published unless someone remembers the list. A known server address lets an attacker try to go around Cloudflare. The security specialist (Agent 17) will rate the exposure.
- **7. Recommended solution:** Move the site into a 'public' folder and copy only that folder into the image; keep nginx.conf, the Dockerfile and documents outside it. Add .git to .dockerignore anyway. Add nginx rules that refuse dotfiles and .conf files. Stop sending staging settings to production: produce one settings file per environment when the image is built. Ask the hosting person to accept web traffic only from Cloudflare.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Nothing is published by accident. Internal settings and server details stay private.
- **10. Expected technical or SEO benefit:** An allow-list web root, environment-specific configuration, and no reliance on undocumented platform behaviour.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The fix branch stops /nginx.conf being downloaded. The structural remedy (serve only a 'public' folder; stop sending staging settings) is not in batch 1.
- **Source:** A05-13

### M-100 — Three old copies of the website are still online: on the staff address and on two Google addresses that still serve an old staff console

- **1. Issue:** Three old copies of the website are still online: on the staff address and on two Google addresses that still serve an old staff console
- **2. Affected page or component:** admin.mavensflytravel.com/<public paths>, mavensfly.web.app, mavensfly.firebaseapp.com; this repository's Dockerfile, deploy.yml, tool/seo and lib/features (non-admin)
- **3. Responsible specialist:** Technical Architecture & System (Agent 05); Technical SEO (Agent 07); Security & Reliability (Agent 17); Google Search & Indexing (Agent 12); AIO & AI Search Readiness (Agent 11)
- **4. Actual evidence:** evidence/LIVE.md: admin.mavensflytravel.com/umrah-packages, /visas, /contact and /package/umrah-economy-15 return 200 with the old storefront pages; mavensfly.web.app and mavensfly.firebaseapp.com return 200 on all seven paths tested, with their own robots.txt and sitemap. This repository's workflow is written to publish the Flutter build to Firebase Hosting on every push and then to wait for https://mavensflytravel.com/version.txt, which no longer exists (404 on 2 December 2026); because that workflow has not completed since 2 October (A05-10), the two Firebase addresses serve whatever was last published. Its Dockerfile still prerenders the old pages (tool/seo/routes.mjs lists 145 routes) and runs tool/seo/indexnow.mjs, which sends that list to IndexNow in the name of mavensflytravel.com with a key file that returns 404 on mavensflytravel.com and 200 on the admin host (checked 2 December 2026; I did not send a ping). Size: 30,948 lines of Dart in lib/features outside admin and 4,914 lines in tool/seo are still built with the console. The old storefront's booking code writes to the same database (lib/data/repositories.dart line 134); I did not exercise it.
  - `evidence:LIVE.md:368` — "| admin.mavensflytravel.com | `/umrah-packages` | 200 |"
  - `evidence:LIVE.md:375` — "| mavensfly.web.app | `/umrah-packages` | 200 |  | 18302 |"
- **5. Current condition:** The old Flutter storefront is still served on the admin address for public paths (all four tested), and on two Firebase addresses. It shows prices from the database rather than from the new site. Every build of the console still prepares those old pages, runs their search checks and tells search engines about them in the public site's name.
- **6. Why it is a problem:** Customers and search engines can still reach an older website with its own booking form that writes to the same database. Work and build time go into pages nobody should see. The IndexNow step no longer does anything useful for the public site (its key file is not on that site).
- **7. Recommended solution:** First decide what happens to campaign pages (A05-91). Then, on the admin address, redirect only the old storefront paths that have a page on mavensflytravel.com to the same path there, and leave /admin, its assets, /version.txt, /healthz and (until replaced) /promo/ alone; test the console sign-in and one campaign page after the change. Replace the Firebase Hosting content with a redirect to mavensflytravel.com or stop publishing there, with the same exception. Remove the IndexNow step and the public-site version check from the console's build. Then plan the removal of the storefront screens and tool/seo from the console.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** One website, one set of prices, one booking flow. Less build time and less to maintain.
- **10. Expected technical or SEO benefit:** No duplicate hosts, a console image that contains only the console, and build steps that match what each system owns.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 3 confirmed with corrections; 2 confirmed; 1 not yet re-checked; 1 added by the skeptic (of 7 specialist findings merged here)
- **Chief Auditor's ruling:** Architecture, search, security, indexing and AI-readiness specialists found the same leftovers. The staff-address part is a server change needing no account; the two Google addresses need the owner's Firebase login. The later lanes add: the staff-address copy invites AI crawlers by name and shows a different Dubai visa fee, so that host needs its own 'keep out' robots file; Google probably folds that copy into the real site already, so the indexing risk is moderate, not severe. Two skeptic cautions on the fix: the redirect must leave /promo/ working until M-158 is decided, and email-and-password sign-in must not be switched off on Firebase (M-174), or every member of staff is locked out. 'Still works' in one report became 'is still served': nobody signed in. Added on re-check (A12-91): the staff sign-in address is kept out of Google only by a robots.txt block, which does not keep an address out; the staff host needs its own 'noindex' header, done in the same change.
- **Merged from:** A05-12 (Technical Architecture & System): Three old copies of the website are still online, and the console's build still acts as the public site's publisher; A07-07 (Technical SEO): An October copy of the old app still answers 200 for every address on mavensfly.web.app and mavensfly.firebaseapp.com; A07-08 (Technical SEO): The staff address admin.mavensflytravel.com still serves the old public storefront pages to anyone; A17-09 (Security & Reliability): A two-month-old copy of the staff console and the customer sign-up is still served at two Google web addresses; A12-05 (Google Search & Indexing): Four hosts answer for the same pages; the Firebase copy's HTML names no official address, and it answers 200 for any address; A11-01 (AIO & AI Search Readiness): The staff address serves a second, older copy of the site that AI crawlers are invited to read, with different visa fees; A12-91 (Google Search & Indexing): The staff sign-in address is kept out of Google only by a robots.txt block, the one method Google says does not keep an address out

### M-101 — The API server runs on an out-of-support Node version and has 18 known weaknesses in its building blocks

- **1. Issue:** The API server runs on an out-of-support Node version and has 18 known weaknesses in its building blocks
- **2. Affected page or component:** server/Dockerfile, server/package.json, server/package-lock.json (the service at api.mavensflytravel.com)
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** $ npm audit --json on a copy of server/package.json and package-lock.json (byte-identical, checked with cmp), 2 December 2026, output in scratchpad/agents/17/npm-audit-server/audit.json: 18 vulnerable packages (2 critical, 5 high, 11 moderate) among 138 production packages. Directly used: nodemailer 9.0.5 (high), firebase-admin 12.7.0 and node-cron 3.0.3 (moderate). Reached through Express 4.22.2: body-parser 1.20.6 (high: a crafted request can tie up the server, GHSA-27r3-jxmh-p828) and proxy-addr 2.0.7 (critical: address spoofing when a trusted subnet is configured, GHSA-jqcg-44mw-7w3h; this server trusts a hop count, not a subnet, so it is probably not exposed, but the fix is free). npm marks 10 of the 18 as fixable without a breaking change and the rest as needing firebase-admin 14 or node-cron 4; check nodemailer by hand, because its advisories list fixed versions in the 10.x line. The image is built from node:20-alpine (server/Dockerfile lines 12 and 17). Node 20 reached end of life on 30 April 2026 (https://endoflife.date/api/nodejs/20.json, read 2 December 2026), so it no longer receives security fixes. The build runs npm ci with --no-audit (line 15), and the repository has no Dependabot or similar file (.github holds only workflows/deploy.yml and uptime.yml). I did not test whether any weakness can actually be used against the live service.
  - `console:server/Dockerfile:12` — "FROM node:20-alpine AS deps"
  - `console:server/Dockerfile:15` — "RUN npm ci --omit=dev --no-audit --no-fund"
- **5. Current condition:** The service that sends supplier WhatsApp messages, customer emails and PDFs is built on unsupported software and nobody is told when a part it uses gets a security fix.
- **6. Why it is a problem:** This server holds the keys that can read and write the whole customer database. Most of the listed weaknesses are ways to make it stop responding rather than ways in, so the likely harm is an outage of supplier messages and the Track page, but an unsupported runtime means the next serious hole will not be patched at all.
- **7. Recommended solution:** (1) Change both FROM lines to node:22-alpine (supported until 30 April 2027) or node:24-alpine (until 30 April 2028; dates from https://endoflife.date/api/nodejs.json, read 2 December 2026) and run the existing server tests. (2) In server/: npm audit fix (non-breaking), commit the lock file, deploy. (3) Plan the two major upgrades (firebase-admin 14, node-cron 4) as a separate tested change. (4) Add .github/dependabot.yml for /server and /functions with a weekly check so updates arrive as small pull requests. (5) Add 'npm audit --omit=dev --audit-level=high' as a warning step in the pipeline once A05-10 is fixed.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Lower chance that supplier messaging, customer emails or tracking stop because of a known, already-fixed fault.
- **10. Expected technical or SEO benefit:** Supported runtime, patched dependencies and an automatic early warning for new advisories.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single report from the package audit tool; run the existing server tests after upgrading.
- **Source:** A17-07

### M-102 — Anyone can send email that appears to come from @mavensflytravel.com: the domain has no DMARC record

- **1. Issue:** Anyone can send email that appears to come from @mavensflytravel.com: the domain has no DMARC record
- **2. Affected page or component:** DNS for mavensflytravel.com (managed in Cloudflare)
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** Public DNS read on 2 December 2026 through Cloudflare's DNS-over-HTTPS service ($ curl -H 'accept: application/dns-json' 'https://cloudflare-dns.com/dns-query?name=_dmarc.mavensflytravel.com&type=TXT'): Status 3, no such record. The domain's SPF record ends in '~all' (soft fail) and names one mailing service. The domain has no MX record, so it cannot receive mail. Output saved in scratchpad/agents/17/dns-checks.txt. The public website shows no email address at all (searched every HTML and JS file for mailto: and @mavensflytravel.com: no match). Which mailbox the server uses for customer emails is a console setting I cannot see.
- **5. Current condition:** Mail servers have no instruction to reject messages that falsely claim to be from the business's domain. A forged 'our bank details have changed' email showing the business's own domain as the sender would not be refused on that ground.
- **6. Why it is a problem:** Customers pay by bank transfer to account numbers they are given. A forged email that shows the business's own domain and a different account number is a known way such payments are stolen, and money sent to the wrong account is hard to recover. The fix costs nothing.
- **7. Recommended solution:** In Cloudflare DNS add a TXT record named _dmarc with 'v=DMARC1; p=none; rua=mailto:<a mailbox the owner reads>' for two weeks to see who sends mail as the domain, then change p to quarantine and later reject. First confirm with whoever set up the mailing service that it signs mail with DKIM for this domain, otherwise real mail (including the console's customer emails, if switched on) would be caught. Only if the owner confirms that nothing sends email from this domain, go straight to 'v=DMARC1; p=reject' and 'v=spf1 -all'. The booking payment step already says 'We never change bank details over a call or message' (assets/js/main.js line 313); the same sentence can be added to /info/payment-methods, which today lists no accounts, and to the WhatsApp greeting (owner's wording).
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Closes the cheapest route to payment-redirection fraud against customers and protects the brand name in inboxes.
- **10. Expected technical or SEO benefit:** DMARC enforcement and a strict SPF policy; reports show every system sending as the domain.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Cloudflare
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Start in report-only mode, as the specialist says, so real mail is not blocked.
- **Source:** A17-08

### M-103 — Staff access: accounts with no saved permissions can do everything, and two owner logins are master keys protected by a password only

- **1. Issue:** Staff access: accounts with no saved permissions can do everything, and two owner logins are master keys protected by a password only
- **2. Affected page or component:** firestore.rules (hasPerm, isSuperAdmin); the Staff screen in the console; the owner's Google accounts
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** firestore.rules lines 105-118: a permission check passes for the owner accounts, for system admins, for a staff account that holds the permission, and also for any enabled staff account that has no permission list and was never 'configured'. The comment above it (lines 59-104) calls this fallback deliberate and temporary, so that nobody was locked out on the day it shipped. Lines 28-35: two named Google addresses are super admin everywhere in the rules; whoever can sign in to either one can read, change and delete everything. The rules do require a verified email (lines 25-28), which is a real protection. What I cannot see without access: how many staff accounts still have no saved permissions, whether 2-step verification is on for the two owner accounts and for staff, whether staff share logins, and whether the web API key is restricted to the business's own domains in Google Cloud.
  - `console:firestore.rules:116` — "|| (myStaff().get('permsConfigured', false) == false"
  - `console:firestore.rules:117` — "&& myStaff().get('perms', {}).keys().size() == 0)));"
- **5. Current condition:** The permission system is enforced on the server, but an account nobody has reviewed is treated as allowed to do everything, including opening passport scans.
- **6. Why it is a problem:** The most likely way customer data leaves a small business is one staff login being misused or stolen, not an outside attack. The fallback means the least-reviewed accounts are the most powerful ones.
- **7. Recommended solution:** Owner, about 30 minutes: (1) open the Staff screen and press Save on the permissions of every account, even if nothing changes; that marks it as configured and ends the fallback for that person. Disable accounts of people who have left. (2) The console is entered with an email and a password, not with Google sign-in. Give the two owner logins long, unique passwords kept in a password manager, and turn on 2-step verification on the two Gmail mailboxes, because a password-reset link sent there opens the console. (3) Tell me the answers to the four unknowns above. Developer, after step 1: delete the fallback from hasPerm and from the API's matching check (server/app.js line 754) so an unconfigured account gets nothing, add a rule test, and consider Firebase's multi-factor sign-in or Google sign-in for the console (A17-91).
- **8. Priority:** Medium — Needs information from the owner
- **9. Expected business benefit:** Each member of staff can see only what their job needs; a stolen password opens far less.
- **10. Expected technical or SEO benefit:** Removes a permissive default from the rules; least privilege is enforced for every account.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Firebase
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The rule is read from code; which accounts are affected only the owner can see. About 30 minutes in the Staff screen. Corrected by the skeptic: the console has no Google sign-in, so Google 2-step verification protects the mailbox and the password-reset route, not the console itself (M-174).
- **Source:** A17-11

### M-104 — The customer's browser picks the booking reference and the time: references can clash, and a wrong phone clock can hide a booking

- **1. Issue:** The customer's browser picks the booking reference and the time: references can clash, and a wrong phone clock can hide a booking
- **2. Affected page or component:** assets/js/mf-config.js (reference and time), functions/booking-track-mirror.js, server/triggers.js, the console's lead lists
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** The reference is today's date plus four random digits made in the browser (mf-config.js line 116): 9,000 possible numbers a day, and nothing checks that a number is free. The tracker keeps one record per reference and overwrites it (booking-track-mirror.js lines 162-163). Chance that at least two of n records made on one day share a number: 10 a day 0.5%, 30 a day 4.7%, 50 a day 12.7%, 100 a day 42% (1 − e^(−n(n−1)/18000)). The record's time also comes from the customer's device (line 129). The server only watches records dated within the last 60 days (server/triggers.js line 247), treats records older than six hours as old imports with no supplier WhatsApp (functions/request-fanout.js line 711), and the console lists the newest 250 by that time. Read from code; no clash was produced and no live data was read.
  - `site:assets/js/mf-config.js:116` — "var n = 1000 + Math.floor(Math.random() * 9000);"
  - `site:assets/js/mf-config.js:129` — "MF.nowIso = function () { return new Date().toISOString(); };"
- **5. Current condition:** Each booking, visa application and trip plan gets a reference made on the customer's phone: the date and four random digits. The time of the booking is the phone's clock. The server and the console trust both.
- **6. Why it is a problem:** With a few bookings a day a clash is rare. At 50 a day it would happen about one day in eight. When it happens, one customer sees another customer's package, amount and status on the Track page, and staff find two bookings under one number. A phone with a badly wrong date makes a booking the server never notices and that sits out of sight in the console.
- **7. Recommended solution:** Do not change the shape of the reference without the owner's decision: the console and the site both validate MF-REQ-<date>-<4 digits>. Changes that need no new numbering: have the server stamp its own 'received' time on every new record and use that for the 60-day window, the six-hour rule and console sorting; make the tracker copy refuse to overwrite a record that carries a different phone number and flag the clash to staff. Longer term, let the server issue the reference and the time (A05-20), in a format the owner approves.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Every reference is unique, so tracking and payment matching stay correct as bookings grow. No booking is lost because of a phone's clock.
- **10. Expected technical or SEO benefit:** Server-issued identifiers and timestamps; listeners and list windows no longer depend on client-supplied values.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Accepted in its interim form (longer random part, server-stamped time). The full remedy depends on the intake service (M-143), which is not accepted yet. Approval changed: the skeptic found the interim fix (a longer random part) alters the shape of the booking number, which the console checks in three places. Numbering is the owner's decision.
- **Source:** A05-07

### M-105 — No monitor in either repository watches the public website or its booking form; the only one checks the API a few times a day

- **1. Issue:** No monitor in either repository watches the public website or its booking form; the only one checks the API a few times a day
- **2. Affected page or component:** .github/workflows/uptime.yml in this repository; mavensflytravel.com has no monitor
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** The only monitor in either repository is uptime.yml. It checks one address, the API's /healthz, and is scheduled every 10 minutes. GitHub's run history ($ gh api "repos/<owner>/Mavensflymainwebsitenew/actions/workflows/uptime.yml/runs?per_page=100", read 2 December 2026) shows it actually ran 1 to 5 times a day from 9 November to 2 December, for example 4 runs on 28 November, 2 on 1 December and 1 on 2 December. Nothing checks the public home page, a booking page or the admin address. The public site has no /healthz and no /version.txt (both 404 on 2 December 2026). Whether the owner uses an outside monitoring service is not known.
  - `console:.github/workflows/uptime.yml:11` — "- cron: "*/10 * * * *""
  - `console:.github/workflows/uptime.yml:2` — "# proxy answered "no available server" for 30+ minutes and nobody was"
- **5. Current condition:** One automatic check exists in the repositories. It looks at the API only, and although it is set to run every 10 minutes GitHub runs it 1 to 5 times a day. Nothing in the repositories watches the public website, the booking form or the staff console address. Whether Coolify, Cloudflare or an outside service alerts the owner is not known.
- **6. Why it is a problem:** If the website or the booking form stops working at night or on a weekend, the first person to notice will be a customer. The repository's own notes describe an API outage of more than 30 minutes in August 2026 that nobody was alerted to.
- **7. Recommended solution:** Use an outside uptime service (many are free) to check the home page, one package page, the API health address and the admin address every few minutes, and to alert two people by SMS, WhatsApp or email. Add one automatic test booking a day against a staging database. Do not rely on GitHub's scheduler for alerts.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The business hears about an outage in minutes, from a monitor, not from a customer.
- **10. Expected technical or SEO benefit:** Independent monitoring of all three public addresses and of the booking path end to end.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Other
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** An outside uptime service in the owner's name; the daily test booking waits for staging (M-032). Title corrected after the skeptic's re-check: that 'nobody is alerted' is not established, because Coolify, Cloudflare or an outside service may send alerts and none of those dashboards could be read.
- **Source:** A05-17

### M-106 — One WhatsApp number carries the whole business: 1,098 WhatsApp links and 388 call links, with no second line, email or stated hours

- **1. Issue:** One WhatsApp number carries the whole business: 1,098 WhatsApp links and 388 call links, with no second line, email or stated hours
- **2. Affected page or component:** Every page (all contact routes point to +92 325 7359610)
- **3. Responsible specialist:** Business Strategy & Model (Agent 01)
- **4. Actual evidence:** evidence/inventory.json: 1,098 WhatsApp links and 388 phone links on 168 pages, all to the same number. A search of the site finds no email address (only form placeholders), no opening hours and no Google Maps link. The home page says the office can be walked into; the Lahore page says visits are by appointment. I cannot see how the number is staffed (one phone or several agents) — only the owner knows.
  - `site:index.html:281` — "A Lahore office you can walk into."
  - `site:travel-agency-in-lahore/index.html:170` — "Visits are by appointment — message us first so a consultant is free when you arrive."
- **5. Current condition:** Every enquiry, booking question, document and payment receipt goes to one mobile number. There is no second route if it is busy, lost, switched off or restricted by WhatsApp.
- **6. Why it is a problem:** If that number stops working for a day in January, the business stops. One inbox also cannot answer the Ramadan rush quickly, and slow replies lose bookings to faster agencies.
- **7. Recommended solution:** Move the number to WhatsApp Business with several staff logged in (or finish the WhatsApp sender approval already started in the staff console). Publish a second phone line and a monitored email address. State real opening and reply hours, add a map link, and set an automatic reply that says when a person will answer.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The business keeps trading when one phone fails, and customers know when to expect an answer.
- **10. Expected technical or SEO benefit:** Contact details can be added to the organisation's structured data (hours, email, map).
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Other
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** A business-continuity point, not a website fault: the single number is consistent everywhere, which is a strength. Hours are M-072 and the map link is M-071.
- **Source:** A01-16

### M-107 — Passport scans and payment receipts are stored as text inside database records

- **1. Issue:** Passport scans and payment receipts are stored as text inside database records
- **2. Affected page or component:** bookings and bookings/{id}/documents records written by mf-booking.js and mf-visa.js; the console's Leads and Bookings lists
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** mf-booking.js writes the receipt image into the booking record itself (line 103) and each document into its own record as a text 'data' field (line 162); mf-visa.js does the same. The console's own code explains the cost (admin_providers.dart line 193) and limits its lists to the newest 250 records to cope. The setup guide says Storage is not used. Arithmetic: one file at the 600 KB limit becomes about 800 KB of text; a booking with a receipt and three documents is about 3.2 MB; the free database tier holds 1 GiB in total (https://firebase.google.com/docs/firestore/quotas, read 2 December 2026), which is roughly 330 such bookings in the worst case. Actual sizes and usage were not measured (no database access).
  - `site:assets/js/mf-booking.js:103` — "receiptUrl: v.receiptDataUri || null,"
  - `site:assets/js/mf-booking.js:162` — "{ title: f.title, fileName: file.name, data: data, uploadedAt: MF.nowIso() });"
- **5. Current condition:** A customer's receipt is saved as a long text string inside the booking record. Passport, CNIC and photo are saved the same way in linked records. Every time the console lists bookings it downloads the receipts too, even though the list never shows them.
- **6. Why it is a problem:** The console downloads more and more as receipts pile up in its lists, so it gets slower and uses more of the free monthly data-transfer allowance. If the project is on the free plan, as the repository's documents say, the 1 GiB of storage is used up after a few hundred to a couple of thousand bookings (my estimate from the file limit), and new records can then be refused. Identity documents sit inside ordinary records, which makes it harder to limit who can see them and to delete them when a customer asks.
- **7. Recommended solution:** Store files in file storage and keep only a link in the record (first confirm that Firebase Storage is available on the project's plan; the deploy guide says the project is on the free plan and Storage is unused; the server already has a Google Drive module). If the receipt is moved out of the booking record as a first step, change the three readers of receiptUrl in the same release (admin_leads.dart line 1079, functions/central-leads.js line 77, functions/request-fanout.js line 492) and keep reading the old field for existing bookings. Plan a one-time move of existing files. Ask the security specialist to set access and deletion rules for identity documents.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The staff console stays fast as bookings grow. Customer identity documents are held in one controlled place and can be deleted on request.
- **10. Expected technical or SEO benefit:** Small records, cheap list queries, no 1 GiB ceiling on documents, clearer access control for personal data.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Related to the 600 KB upload limit (M-006). Accepted first step: stop putting the receipt inside the booking record. Moving to file storage changes where identity documents are kept and is the owner's decision.
- **Source:** A05-08

### M-108 — The public website has no automated checks: every change goes live untested

- **1. Issue:** The public website has no automated checks: every change goes live untested
- **2. Affected page or component:** The whole MavensflyHTML repository (174 HTML files, 15 scripts, nginx.conf, Dockerfile)
- **3. Responsible specialist:** Technical Architecture & System (Agent 05); Technical SEO (Agent 07); Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** $ git ls-files in the site repository lists 219 files: no test, no workflow, no package.json, and README.md is 0 bytes. GitHub reports 0 workflows for the repository (gh api repos/<owner>/mavensflyhtml/actions/workflows → total_count 0, read 2 December 2026). Faults that are live today and that a basic check would have stopped: the logo address in the company data on 167 pages returns 404 (curl https://mavensflytravel.com/logo.png → 404, 2 December 2026); 'Live URL:' labels on 166 pages; 64 pages with double-escaped characters in their sharing tags, 35 real pages missing from the sitemap and all 724 images without width and height (evidence/INVENTORY.md); a booking option that leads to an address that returns 404 (A05-15); the Umrah visa form that saves nothing (A05-01).
  - `site:Dockerfile:1` — "# MavensFLY static site — Coolify Dockerfile build (no build step)."
  - `site:about/index.html:51` — ""logo": "https://mavensflytravel.com/logo.png","
- **5. Current condition:** A change to the public site is pushed to the main branch and published. Nothing checks it first: not the links, not the prices, not the forms. The staff console's repository, by contrast, has about 20 automatic checks and many tests.
- **6. Why it is a problem:** The site takes bookings and shows prices and bank accounts. One wrong edit in one of 174 files can break a form or publish a wrong price and nobody finds out until a customer says so. The faults listed in the evidence are all of that kind.
- **7. Recommended solution:** Add a GitHub Actions workflow to the site repository that runs on every push and pull request: (1) every link, image and structured-data address resolves; (2) no forbidden words such as 'Preview' or 'Live URL' in pages; (3) every price matches the one price list (A05-03); (4) every real page is in the sitemap or on a short list of deliberate exclusions; (5) every page with a form loads the wiring scripts; (6) four browser tests using the site's built-in test hook: booking, visa application, trip plan and tracking; (7) the nginx config is valid. Publish only when the run is green.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Broken forms, wrong prices and demo text are caught before customers see them. Changes can be made faster and with less fear.
- **10. Expected technical or SEO benefit:** A safety net for a hand-edited site; regressions found in minutes; the base for every later improvement.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 2 confirmed; 1 confirmed with corrections (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Three specialists propose the same guard from three sides (forbidden words and prices, links and sitemap, the form tests). Downgraded from High: it prevents the next regression but repairs nothing a customer meets today. The 18 QC scripts from this audit are a ready start.
- **Merged from:** A05-09 (Technical Architecture & System): The public website has no automated checks: every change goes live untested; A07-22 (Technical SEO): Add an automatic check before every publish so orphan pages, sitemap gaps and broken tags cannot ship again; AQC-07 (Chief Auditor QC: functional flow testing): Turn this test run into a repeatable release check, and test the real save on staging before each change to the forms

### M-109 — MavensFLY's headline promises are the same ones at least six Lahore rivals make; choose one position and build the proof for it

- **1. Issue:** MavensFLY's headline promises are the same ones at least six Lahore rivals make; choose one position and build the proof for it
- **2. Affected page or component:** Home page, /about, /umrah-packages and every page headline
- **3. Responsible specialist:** Competitor & Market Intelligence (Agent 19)
- **4. Actual evidence:** The home page promises a Lahore office you can walk into, transparent pricing, a price confirmed before you pay and WhatsApp support. On 2 Dec 2026 the same promises appeared on Muhammad Travels (full price up front, confirmed in writing before payment), Basma (two Lahore offices, written quotations, 'transparent PKR pricing'), Hisar (Kalma Chowk office, book on WhatsApp), Rayan ('fully transparent pricing - no hidden charges'), Pak Tours ('the price we quote is the price you pay') and Travels Scope (Gulberg office, WhatsApp, call-back), and three of them (Muhammad Travels, Hisar, Trips.pk) back the promise with more detail than MavensFLY shows (A19-01). The site also blurs its own message: /about says 'We specialize in Umrah & Hajj packages' while /hajj-packages says no Hajj packages are sold. Five positioning options with evidence for and against each are set out in the report (docs/enterprise-audit/agents/19-competitors.md, 'Positioning options'): 1 the agency that shows its working; 2 one Lahore desk for the whole trip; 3 Umrah paid over time at no extra charge; 4 the Umrah office for south Lahore; 5 first Umrah, fully guided.
  - `site:index.html:281` — "A Lahore office you can walk into."
  - `site:index.html:131` — "transparent pricing, WhatsApp support and payment by bank transfer with receipt upload or cash at our office."
- **5. Current condition:** Nothing on the first screen tells a visitor why MavensFLY rather than the six other Lahore agencies saying the same words. The things that are different (request tracking, booking without an account, honest wording, a written instalment plan) are not in the headline. Correction from the independent re-check: Replace 'The things that are different (request tracking, booking without an account, honest wording, a written instalment plan) are not in the headline.' with 'The things that are different (request tracking, booking without an account, honest wording) are not in the headline, and two of them have open faults found by colleagues (A17-92, A01-05); the instalment plan is unconfirmed (A19-05).'
- **6. Why it is a problem:** A message every rival shares cannot win a comparison. The site's real advantages are unusual in this market and are currently invisible to a first-time visitor.
- **7. Recommended solution:** Add before the last sentence: 'Do not put tracking, online booking or the instalment plan in the headline until three colleague findings are closed: /track must stop showing a booking to anyone who types the customer's mobile number (A17-92), the booking form must stop asking for a payment receipt before the price is confirmed (A01-05), the Umrah visa form must really save (A01-01), and the instalment terms must be confirmed (A19-05). Until then lead with what is already true and checkable: the Township office, the written price before payment, the visa fee tables.'
- **8. Priority:** Medium — Recommendation
- **9. Expected business benefit:** A reason to choose MavensFLY that a rival cannot copy by changing a sentence.
- **10. Expected technical or SEO benefit:** One clear subject per key page instead of a list of services, which also helps the pages rank for what they are about.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The specialist marks the advice as judgement, not a finding. Worth deciding only after the proof exists (M-013, M-014).
- **Source:** A19-09

### M-118 — FAQ page: 14 of 24 answers send the reader to another page, none has a link, and 'When is Ramadan 2027?' is not answered

- **1. Issue:** FAQ page: 14 of 24 answers send the reader to another page, none has a link, and 'When is Ramadan 2027?' is not answered
- **2. Affected page or component:** /faqs
- **3. Responsible specialist:** UI/UX (Agent 03); Answer Engine Optimization (Agent 09); Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Read all 24 visible questions in faqs/index.html (from line 141). (1) 'When is Ramadan 2027?' is answered 'Ramadan 2027 departure dates are confirmed when you enquire', while /ramadan-umrah-packages-2027 line 202 answers the same question with dates: 'about 8 February to 9 March 2027, subject to the sighting of the moon'. (2) 14 of the 24 answers refer to a page or a guide and there are 0 links inside the answers (colleague A03-25 counted 15 by a slightly different rule). Several open with the pointer instead of the answer: 'The documents list is published on MavensFLY's Umrah visa page — check that page, not a general blog list', 'The Ihram guide lists the restrictions'. (3) 5 answers speak about the company in the third person ('MavensFLY offers', 'MavensFLY's packing guide'), which reads as text written for a machine. (4) 'What should men and women wear in Ihram?' answers for men only: 'Men wear the two unstitched cloths.' What works: the first five answers (visa time, visa fees, payment, what is included, departure cities) are direct and 13 to 32 words long.
  - `site:faqs/index.html:145` — "<details><summary>When is Ramadan 2027?</summary><p>Ramadan 2027 departure dates are confirmed when you enquire"
  - `site:ramadan-umrah-packages-2027/index.html:202` — "<summary>When is Ramadan 2027 for Umrah?</summary><p>Ramadan 1448 AH is expected to run from about 8 February to 9 March 2027, subject to the sighting of the moon."
- **5. Current condition:** The page called 'Questions, answered.' answers about half of its questions and sends the reader to find the rest, without a link to tap.
- **6. Why it is a problem:** An answer that begins 'see the guide' cannot be quoted by an answer box or read aloud by an assistant, and a person on a phone will not go looking. The Ramadan date is being searched now, ten weeks before Ramadan.
- **7. Recommended solution:** Rewrite each answer so the first sentence is the answer itself, in the company's own voice ('we', not 'MavensFLY'). Copy the Ramadan dates from the Ramadan page. Complete the Ihram clothing answer for women from the Ihram guide. After the answer, add one link to the fuller page. Group the questions as A03-25 proposes. All text can come from pages that already exist; no new facts.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The FAQ page becomes the one place a customer, or an assistant answering for them, gets a complete reply in one tap.
- **10. Expected technical or SEO benefit:** 24 self-contained question-and-answer pairs with internal links to 10 or more deeper pages that today have few links.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 not yet re-checked; 1 confirmed with corrections (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Three specialists read the same page (UI, answers, content) and count slightly differently: 14 or 15 of 24 answers point elsewhere, and 10 read as notes about the website. Raised from Low to Medium and moved under answers: this is the page built to answer questions, the Ramadan date it withholds is printed on the Ramadan page, and the fix needs no new facts. Rewrite each answer in the first person with the answer first, then one link, and group the questions.
- **Merged from:** A03-25 (UI/UX): FAQ page: 24 questions in one ungrouped list, and 15 answers point to a page or guide without linking to it; A09-03 (Answer Engine Optimization): FAQ page: 'When is Ramadan 2027?' is not answered, 14 of 24 answers send the reader elsewhere, and none has a link; A14-09 (Content Strategy & Copywriting): FAQ page: three questions are not answered, and 13 of 24 answers name a page or guide with no link, six in the third person

### M-148 — Off its own website the company is nearly invisible: 5 searches found one job advert; list it on Bing, Apple Maps and real directories

- **1. Issue:** Off its own website the company is nearly invisible: 5 searches found one job advert; list it on Bing, Apple Maps and real directories
- **2. Affected page or component:** The brand's presence on other websites: profiles, maps, directories, review sites, news, public registers
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13); Generative Engine Optimization (Agent 10)
- **4. Actual evidence:** Five web searches on 3 December 2026 with the search tool available to me, which searches from the United States and writes its own AI summary of the results. It is not Google Pakistan (full log: research-log.txt in my scratch folder). (1) "MavensFly" Travel Tours Lahore: no result about the company; the tool's summary said 'I found no results ... I can't confirm whether it exists'. (2) "Mavens Fly" travel and tours Lahore Township: first result the job-board profile https://www.mustakbil.com/companies/company/138370; the summary described the company from that job advert alone and added 'I found no evidence that it operates in Lahore Township'. (3) The phone number in three formats: no page carrying it. (4) mavensflytravel.com: the website itself was not returned; unrelated businesses with 'Maven' in the name were. (5) The two social handles from the site's hidden data: no profile returned. By kind of place: own website, not returned; social profiles, none returned (three addresses exist in the hidden data, index.html line 63; a colleague could not open them, A02-07); map or Google Business Profile, none (A13-10); business directories, none (A13-17); review sites, none (A13-09); news or press, none; encyclopaedia or knowledge-base entry, none; job board, one. The second search also returned a public list from the Punjab tourist-services department, https://dts.punjab.gov.pk/system/files/RENEWED.pdf (created 27 Feb 2026, serial numbers to 404). I extracted its text: no entry contains 'Maven'. That file lists renewed licences only and proves nothing by itself about MavensFLY; I record it because an assistant will read the same file. This matches colleagues' 34 searches on 2 Dec (A02-08, A08-16, A13-10).
  - `site:index.html:63` — ""https://www.facebook.com/profile.php?id=61570379166128","
- **5. Current condition:** A search-fed assistant using an index like the one I could test has one third-party page to go on: a company profile on the job board Mustakbil, spelled 'Mavensfly Travel and Tours', giving 'Founded Jan 2022' and one closed vacancy from May 2026 (A13-15). In two separate tests the tool's own summary said it could not confirm the company exists. Whether Google in Pakistan, the Google Business Profile or the three social profiles tell a better story is not known and only the owner can check (A08-16, A13-10).
- **6. Why it is a problem:** Generative engines do not take a company's word for itself. They look for the same name, address and phone on independent places, and they repeat what those places say. With almost no footprint, the honest answer an assistant gives a customer is 'I could not verify this agency', which for a pilgrimage payment is a lost enquiry. The cure is slow, legitimate and entirely in the owner's hands.
- **7. Recommended solution:** Steps the owner can take himself, in this order, always with the one approved name, address and phone (A13-07). (1) Confirm on a phone in Pakistan what Google shows for the name, and complete the Google Business Profile (A13-10). (2) Bing: verify the site in Bing Webmaster Tools and create Bing Places (docs/OWNER-TODO.md, Task 4 and line 159); Microsoft's Copilot answers from Bing's index. (3) Correct the job-board profile: name, founding year, address, website. (4) Make the Facebook, Instagram and TikTok profiles carry the same name, address, phone and website link, and link them visibly from the site (A13-13). (5) Create a LinkedIn company page and link the founder's own profile to it. (6) If the company holds a Punjab tourist-services licence, check that the public list shows the same name and address, and publish the licence number on /about (A02-02). (7) Bing Places, Apple Business Connect and two or three real Pakistani directories (A13-17). (8) Ask every returning customer for a Google review (A13-09). (9) Earn mentions: answer real questions in the company's own name where Pakistani pilgrims ask them (docs/BACKLINKS.md line 101 lists places), and offer local reporters a short factual note each season built from the company's own dated prices. Do not: buy reviews or 'directory packages', pay for articles presented as news, or write a Wikipedia page about the company (a small agency is unlikely to meet its rules for inclusion, and pages written by the subject are usually removed).
- **8. Priority:** Medium — Needs information from the owner
- **9. Expected business benefit:** When a customer asks an assistant or a search engine whether MavensFLY is real, independent places answer yes, with the same details the website gives.
- **10. Expected technical or SEO benefit:** Consistent third-party references to one name, address and phone, which is what search and answer engines use to confirm an organisation.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: Other
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 2 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** An opportunity became a finding when the AI-citation specialist searched: five searches found one job-board page, which spells the name differently and gives another founding year (M-055), and the search tool's own summary could not confirm the company exists. Raised from Enhancement to Medium, not the High the specialist gave: the searches used a US-based tool, not Google Pakistan, so like M-020 this is something for the owner to confirm. Do it after the name (M-054) and address are settled, starting with the Google profile (M-021). Real listings only, identical details, no paid bulk submissions.
- **Merged from:** A13-17 (Local SEO & Google Business): List the business on the other map services and a few real Pakistani directories, with the identical name, address and phone; A10-06 (Generative Engine Optimization): Seven searches with a US-based tool on 3 Dec 2026 found one job-board profile and nothing else about the company; what customers in Pakistan see is not known

### M-161 — No price, fee or processing time says when it was last checked: 50 price tables on 47 pages carry no date

- **1. Issue:** No price, fee or processing time says when it was last checked: 50 price tables on 47 pages carry no date
- **2. Affected page or component:** Price tables on /, /umrah-cost-from-pakistan, /services, /flights, /hotels, /transport, /ramadan-umrah-packages-2027, 20 /visas/<country> pages and 20 /umrah-packages/<city or length> pages
- **3. Responsible specialist:** Generative Engine Optimization (Agent 10); Answer Engine Optimization (Agent 09); Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Script citable.py over the site's HTML: 50 tables on 47 pages, all of them price or fee tables. I looked 400 characters either side of every table for a month and year, 'as of', 'updated', 'checked on' or 'valid until': 1 of 50 matched, the Ramadan table, and those are travel dates, not the date the prices were set. 10 tables on 9 pages have a caption; the caption on the cost page reads 'indicative PKR figures already published on this site'. No Product block has a price validity date (0 uses of priceValidUntil in the HTML; A07-21). The only year attached to a price is in a question on the home page, 'How much does an Umrah package cost from Pakistan in 2026?', which will be wrong in four weeks (A01-13). The tables themselves are useful first-hand data, for example the Economy price by departure city: PKR 285,000 from Lahore, 295,000 from Multan and Peshawar, 298,000 from Faisalabad.
  - `site:umrah-cost-from-pakistan/index.html:145` — "<caption>Umrah cost components — indicative PKR figures already published on this site</caption>"
  - `site:index.html:404` — "<summary>How much does an Umrah package cost from Pakistan in 2026?</summary>"
- **5. Current condition:** Prices are published as 'indicative' with no date. Nobody reading a table, person or machine, can tell whether it was checked last week or last season.
- **6. Why it is a problem:** Price is the most asked Umrah question, and the answer an assistant gives is a figure with a date and a source: 'from PKR 285,000 as of December 2026, according to ...'. A table without a date is either skipped in favour of a rival that prints 'prices in November 2026' (A08-17), or quoted long after it is stale, which then makes the company look wrong. A date also helps the owner: it shows at a glance which tables have not been reviewed.
- **7. Recommended solution:** As written, with one caution: 'keep the date in one place so it changes everywhere together' is not possible today, because the site has no build step and each table is typed into its own file. Either do this after the single price source in A05-03, or accept 47 hand edits each time and start with the three pages people quote from: /umrah-cost-from-pakistan, /umrah-packages and the home page. Do not fill the date in with a script that writes today's date; that would repeat the fault found in A10-02.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The company's prices can be quoted with a date and its name, and stale prices become visible to the owner before a customer finds them.
- **10. Expected technical or SEO benefit:** Dated, captioned tables; price validity present in both the visible page and the structured data.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 2 confirmed, relabelled; 1 not yet re-checked (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Three lanes (AI citation, answers, content) counted the same absence; one rated it High. Ruled Medium: an undated price is a weakness, not an error, and the three main package prices were found consistent wherever they appear. The date is worth printing only after the owner has gone through the price ledger (about 30 lines) and signed it; it is set by a person when prices are really checked, never automatically, and belongs with the single price source (M-034). The '2026' in headings and questions is M-015.
- **Merged from:** A10-05 (Generative Engine Optimization): 50 price tables on 47 pages show no date the prices were checked, so a quoted price cannot be dated; A09-05 (Answer Engine Optimization): No price, fee or processing time on the site carries a 'checked on' date; four questions still ask about '2026'; A14-03 (Content Strategy & Copywriting): 99 different rupee amounts appear on 122 of 174 pages and not one says when it was last checked

### M-162 — Rules and fees on 26 guides and 20 visa pages have no source, no visible date and no named author; no page links to an official site

- **1. Issue:** Rules and fees on 26 guides and 20 visa pages have no source, no visible date and no named author; no page links to an official site
- **2. Affected page or component:** 26 /guides/<topic> pages, 20 /visas/<country> pages; outbound links on all 167 pages
- **3. Responsible specialist:** Google Search & Indexing (Agent 12); Generative Engine Optimization (Agent 10)
- **4. Actual evidence:** evidence/inventory.json lists 6,775 links across the site: 4,949 internal, 1,098 WhatsApp, 388 phone and 340 in-page. Not one goes to another website. A direct search of the HTML agrees: the only outside address in any link is wa.me. The 26 guides give rules that change (vaccinations, the mahram rule, visa validity, overstay penalties) in 198-380 words each; the 20 visa pages give fees and processing times. In the hidden data of all 26 guides the publication date is the same day, 2026-07-04, the modified date is the same day, 2026-11-18, and the author is the company, not a person (for example guides/umrah-visa-requirements-pakistan/index.html line 86). Neither date is shown to the reader (A07-21). Wording counts in evidence/main_text.json: 'official' appears on 5 guides and 'embassy' on 9 visa pages, never with a link. 14 visa pages still print a builder's label inside the fee sentence (visas/uae/index.html line 156; A08-11, A19-07). Google's helpful-content questions (read 3 December 2026) include 'Does the content present information in a way that makes you want to trust it, such as clear sourcing', 'Is it self-evident to your visitors who authored your content?' and 'Are you changing the date of pages to make them seem fresh when the content has not substantially changed?'.
  - `site:guides/umrah-visa-requirements-pakistan/index.html:86` — ""datePublished":"2026-07-04","dateModified":"2026-11-18","author":{"@type":"Organization","name":"MavensFly Travel & Tours"}"
  - `site:guides/umrah-visa-requirements-pakistan/index.html:141` — "Women no longer require a mahram under current Saudi rules, though some airlines"
- **5. Current condition:** A reader is told what Saudi or embassy rules are and what a visa costs, with nothing to show where the statement comes from, when it was last checked or who checked it. All 26 guides claim the same two dates in data only Google sees.
- **6. Why it is a problem:** Visa and pilgrimage rules affect people's money and travel plans, the class of topic where Google says it gives most weight to trust. An unsourced, undated rule is also a business risk: if it is out of date the customer blames the agency. I could not check the accuracy of the rules themselves; that needs the owner or the official sources.
- **7. Recommended solution:** On each of the 46 pages add one visible line under the heading: 'Checked on <date> by <name, role> against <official source>', with a link to that source (for Umrah: the Saudi Ministry of Hajj and Umrah and the Nusuk platform; for each visa: the embassy, consulate or official visa centre page). Put the true publication and last-check dates in the page data instead of one date for all 26, and change a date only when the text was really re-checked. Name a real person as author or reviewer and link the name to the About page. Start with the 10 pages the owner sells from most. Remove the '(live SEO copy)' label and settle on one fee per visa (A19-07).
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Customers can see the advice is current and checked; fewer disputes when a rule changes.
- **10. Expected technical or SEO benefit:** Pages meet the 'who, how, sourcing' points of Google's own guidance; dates in the data become truthful and match what the reader sees.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed with corrections; 1 confirmed, relabelled (of 3 specialist findings merged here)
- **Chief Auditor's ruling:** Indexing and AI-citation specialists found the same gap; the indexing report is primary because its skeptic confirmed the counts. Rated High once and Medium twice: ruled Medium, because the pages are honest and readable and nobody checked whether the rules themselves are wrong (the Umrah ones are M-159). Accepted: a 'checked on <date> against <official source>' line with a link, and true dates in the page data instead of one shared date for all 26 guides. A named author only with that person's consent; 'MavensFLY Umrah desk, Lahore' is acceptable. Nothing about a person's experience may be invented.
- **Merged from:** A12-04 (Google Search & Indexing): No page links to an official source: 26 guides and 20 visa pages state rules and fees with no source, no visible date and no named author; A10-03 (Generative Engine Optimization): Not one of the 168 pages links to an outside source: vaccination, visa and Hajj facts and a '2 million pilgrims' figure stand unsupported; A10-02 (Generative Engine Optimization): All 26 guides are anonymous and undated on the page: no named person, no visible date, one shared publish date in the hidden data

### M-163 — All 26 guides open with a slogan while the short answer sits in hidden data; none has a list, a table or a link in its text

- **1. Issue:** All 26 guides open with a slogan while the short answer sits in hidden data; none has a list, a table or a link in its text
- **2. Affected page or component:** All 26 /guides/<topic> pages
- **3. Responsible specialist:** Answer Engine Optimization (Agent 09); Generative Engine Optimization (Agent 10); Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Measured from the 26 guide files (script: scratchpad/agents/09/struct.py, results in struct.json). The first line under the main heading is 4 to 11 words on every guide, for example 'What is actually needed, and what is not' and 'The four pillars of Umrah explained simply'. Each file also holds a ready-made summary of 37 to 87 words that answers the topic directly, but only inside the Article data block that visitors never see; the page description shows it cut off at about 153 characters. On 22 of the 26 guides the opening sentence of that summary appears nowhere in the visible page; on the other 4 it appears further down. Across the 26 guides: 0 tables, 0 numbered lists, 0 visible dates, 0 visible question-and-answer blocks, and 2 section headings written as a question ('Train or road?', 'Ground floor or upper?'). Guides are 199 to 386 words long. The phone screenshot guides__umrah-visa-requirements-pakistan--mobile-fold.jpg shows the first screen: heading, slogan, three chips, no answer.
  - `site:guides/umrah-visa-requirements-pakistan/index.html:135` — "<p class="lede">What is actually needed, and what is not</p>"
  - `site:guides/umrah-visa-requirements-pakistan/index.html:86` — ""description":"You need a machine-readable passport valid six months beyond travel, a white-background photo, proof of meningococcal ACWY and polio vaccination"
- **5. Current condition:** A visitor, a voice assistant or an AI summary that opens a guide meets a slogan first. The two or three sentences that actually answer the question exist, but only in data meant for machines, and Google's own rules say hidden data should mirror the page, not replace it.
- **6. Why it is a problem:** Answer boxes and AI summaries lift a short, complete passage that sits directly under a clear heading. The guides are the pages that match what people ask ('Umrah visa requirements for Pakistanis', 'how to perform Umrah'), and they are the pages least able to be quoted. The text is already written, so this is the cheapest gain in the whole area.
- **7. Recommended solution:** On each guide, show the existing summary as the first paragraph under the heading (keep the slogan as a small line above it if the owner likes it). Check each summary against the body first: a few differ slightly from the section text. Then turn the section headings that hide a question into the question itself, for example 'The documents' becomes 'What documents do Pakistanis need for an Umrah visa?' and 'How long it takes' becomes 'How long does an Umrah visa take?'. Add a visible 'Checked on <date>' line (see A09-05). No new facts are needed.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The 26 guides start working as answers that carry the MavensFLY name, instead of pages a reader has to dig through.
- **10. Expected technical or SEO benefit:** Visible text and hidden data say the same thing; each guide gains a 40 to 90 word passage under its heading that a search or AI system can quote.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 3 not yet re-checked; 1 confirmed with corrections; 1 confirmed (of 5 specialist findings merged here)
- **Chief Auditor's ruling:** Five reports from three lanes with one remedy: show the short answer that is already written at the top of each guide, mark steps and checklists as real lists, and link each guide to the matching service page. One specialist rated it High; ruled Medium, because the guides read well for people and the gain in answer boxes and AI summaries cannot be measured from here. The 'answer block' pattern is accepted as the house pattern for the 12 pages named, seasonal guides first. Not accepted: lengthening guides for its own sake. Any religious instruction is read by a qualified person before it is published.
- **Merged from:** A09-01 (Answer Engine Optimization): All 26 guides open with a slogan; the short direct answer already written for each one sits in hidden data; A10-04 (Generative Engine Optimization): Guides hold nothing a machine can lift whole: 26 guides, 0 tables, 0 lists; the 'Packing Checklist' is four paragraphs; A14-10 (Content Strategy & Copywriting): 26 guides are well written but short (82 to 268 words), have no links in the text, show no date and never mention what MavensFLY sells; A09-10 (Answer Engine Optimization): Adopt one answer-block pattern on the 12 pages that match what people ask: question heading, 40–60 word answer, table or list, date; A09-07 (Answer Engine Optimization): Steps are never marked as a numbered list: 0 of 168 pages use one, and the Umrah visa steps are written inside a sentence

### M-164 — No page states the company's facts in one place: name, what it sells, founding year, registration and who runs it differ or are missing

- **1. Issue:** No page states the company's facts in one place: name, what it sells, founding year, registration and who runs it differ or are missing
- **2. Affected page or component:** /, /about, the footer on 168 pages, and the TravelAgency structured data on 167 pages
- **3. Responsible specialist:** Generative Engine Optimization (Agent 10)
- **4. Actual evidence:** I compared the four places a machine reads first, on 3 Dec 2026. NAME: the home page label reads 'MavensFLY Travel & Tours — Lahore' (index.html line 129), the first sentence 'MavensFly Travel & Tours' (line 131) and the hidden business data 'MavensFly Travel And Tours Pvt Ltd' (line 47); colleagues counted seven spellings site-wide (A13-07). WHAT IT SELLS: home sentence 'Umrah packages, Umrah visa processing, international tours and visit visas'; About page 'We specialize in Umrah & Hajj packages, international tours ... visa services and flight bookings' (about/index.html line 144), while the Hajj page says 'Explainer only — no Hajj packages sold here' (hajj-packages/index.html line 135); footer on 168 pages 'Umrah packages, visas and air ticketing'; the hidden data lists three offers only: Umrah Packages, International Tours, Visa Assistance (index.html lines 68-70), although the site also has pages selling flights, hotels, transport and group tickets. SINCE WHEN: 'Trusted since 2014' and '10+ Years of Expertise' appear only on /about; the hidden data has no founding year; a public job-board profile says 2022 (A13-15). REGISTRATION: 'Government Registered' with no register and no number (A02-02). PEOPLE: the founder is named once, on /about line 163, with no photograph, no description and no link. A search of all 174 HTML files for foundingDate, legalName, founder or a Person entry in the structured data found 0 files. PHONE AND ADDRESS: these do agree everywhere (see strengths).
  - `site:index.html:47` — ""name": "MavensFly Travel And Tours Pvt Ltd","
  - `site:index.html:131` — "MavensFly Travel &amp; Tours is a Pakistani travel agency for Umrah packages, Umrah visa processing, international tours and visit visas."
- **5. Current condition:** An AI system reading the site can reliably learn the phone number, the Lahore address and the three Umrah prices. It cannot learn one agreed name, the year the business started, which body registered it and under what number, or who runs it. It will also find Hajj described both as a speciality and as something not sold here.
- **6. Why it is a problem:** Assistants such as ChatGPT, Gemini, Copilot and Meta AI build their description of a business from statements that agree with each other, on the site and across the web. Where the statements disagree, the assistant picks one, hedges ('I could not confirm') or leaves the business out. For a purchase the size of an Umrah, the questions people put to an assistant are exactly these: is it registered, since when, who runs it, where is the office. Today the site gives no answer a machine can quote with confidence.
- **7. Recommended solution:** Write the company's facts once, have the owner approve them, and reuse the same words everywhere. (1) Open /about with a plain two-sentence definition, for example: 'MavensFLY Travel & Tours is a travel agency in Township, Lahore, Pakistan. It sells Umrah packages, Umrah and visit visas, air tickets, hotels, transport and international tours to customers across Pakistan.' (2) Under it, a 'Company facts' table: public name; registered name exactly as on the certificate; registering body and number; tourist-services licence number if one is held; year the business started; founder and role; office address; phone and WhatsApp; opening hours; what is sold; what is not sold (Hajj: information only); how payment works; the date these facts were last checked. A row the owner cannot confirm is left out, never guessed. (3) Put the same facts in the hidden TravelAgency data: legalName, foundingDate, founder (a Person with name and jobTitle), the registration number, a description identical to the visible definition, and every service actually sold. (4) Use the same definition sentence in the footer and on the home page, and change 'Umrah & Hajj packages' on /about to match what is sold. A drafted fact sheet already exists in this repository (web/llms.txt, see A10-08). This depends on the owner's answers to A02-02, A13-07 and A13-15.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** An assistant asked 'is MavensFLY a registered travel agency in Lahore?' has one consistent, checkable answer to repeat, instead of a hedge or a rival's name.
- **10. Expected technical or SEO benefit:** One entity description that is identical in the visible text and in the structured data, with the fields (legal name, founding date, founder, identifier) that knowledge graphs use to recognise an organisation.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Rated High by the specialist; ruled Medium because its serious parts are already counted: the unproven registration (M-013), the seven spellings of the name (M-054) and the founding year (M-055). What this adds is the remedy that ties them together: one 'Company facts' block on the About page, approved by the owner and repeated word for word in the footer, the hidden business data and a short 'questions about MavensFLY' section. Only facts the owner can evidence go in it, and Hajj is described the same way everywhere (M-049).
- **Merged from:** A10-01 (Generative Engine Optimization): No single statement of who the company is: home page, About page, footer and hidden data describe it four different ways; A10-09 (Generative Engine Optimization): Questions about the company itself are answered on no main page; the only 'Is it registered?' answer says 'Yes' and names no register

### M-170 — '19 countries' stands for two different lists: Oman, Sri Lanka, Vietnam and Cambodia have working application forms but are on no visa list

- **1. Issue:** '19 countries' stands for two different lists: Oman, Sri Lanka, Vietnam and Cambodia have working application forms but are on no visa list
- **2. Affected page or component:** /visas, / (enquiry box), /services/visit-visas, 12 /travel-agency-in-<city> pages, 19 /apply-visa/<country> pages
- **3. Responsible specialist:** Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Listed the folders in /home/user/mavensflyhtml/visas and /apply-visa and the 20 card headings in visas/index.html. The visa list has 20 cards: Saudi Arabia (Umrah), 13 other countries, five Schengen members shown one by one (Italy, France, Spain, Germany, Greece) and one 'Schengen' card. The application forms cover a different 19: they include Cambodia, Oman, Sri Lanka and Vietnam, which appear on no visa list, card or menu (their forms show the fee as 'On enquiry'), and they have no form for the five Schengen members (the Schengen form covers them). The home enquiry box offers 'Umrah visa only' and, separately, 'Visit visa (19 countries)'. /travel-assistant gives a third list of 13 names plus Schengen, without Indonesia. Put together, the site holds pages for 22 visit-visa countries besides Saudi Arabia.
  - `site:visas/index.html:138` — "The list above is the live /visas list — 19 countries, plus Schengen (Europe) as one region entry."
  - `site:apply-visa/oman/index.html:127` — "Oman Visa"
- **5. Current condition:** The number 19 is repeated on 35 pages but stands for two different sets. Four destinations the site can take an application for are invisible to visitors.
- **6. Why it is a problem:** A figure repeated on 35 pages should be exactly right. Whether there is demand for Oman, Sri Lanka, Vietnam and Cambodia visas was not measured; if MavensFLY handles them, they are products the visa list does not show.
- **7. Recommended solution:** Owner to confirm the true list of countries handled. Then: (1) show every country that has a form as a card on /visas; (2) stop repeating a count in the copy and say 'visit visas for Dubai, Turkey, Malaysia, the UK, Schengen and more', with the full list on /visas; (3) if a number is kept, state it once, on /visas, and make it match the cards. Delete the sentence 'The list above is the live /visas list', which is a note about the website and not information for the customer.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Four more visa products become visible, and a repeated headline number can no longer be shown to be wrong.
- **10. Expected technical or SEO benefit:** One list of countries feeds the visa hub, the forms and the copy, so they cannot drift apart again.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single report, counted from the site's folders; not yet re-checked by a skeptic. Kept separate from the visa hub (M-018): there the cards do not link to their pages, here four countries have no card at all and a number repeated on 35 pages is not exact. The owner first confirms which countries are really handled. The four hidden forms share the open faults of the other application forms (M-002), which are fixed before any of them is linked.
- **Source:** A14-07

### M-171 — Promises the team cannot always keep: 'never delays your visa' on 20 pages, 'answer within minutes' on 27, '24/7 human support' on 22

- **1. Issue:** Promises the team cannot always keep: 'never delays your visa' on 20 pages, 'answer within minutes' on 27, '24/7 human support' on 22
- **2. Affected page or component:** 20 /visas pages; 26 guides and /guides; 19 /apply-visa forms and 3 /book forms; /contact
- **3. Responsible specialist:** Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Counted exact phrases in evidence/main_text.json: 'never delays your visa' on 20 pages; 'answer within minutes' on 27; 'Secure checkout' and '24/7 human support' on 22 form pages (the site has no checkout: payment is by bank transfer or cash); 'usually same day' on 23; 'quotes within the day' on 9; 'no lead is ever dropped' on the contact page. The site's own best line contradicts the absolutes: the travel-assistant page says 'No honest agency can guarantee a visa'. Opening hours are stated nowhere (A13-05) and the unproven badges are reported in A01-11; this issue is about the promise wording.
  - `site:visas/saudi-arabia-umrah/index.html:159` — "We check every document before filing, so a missing paper never delays your visa."
  - `site:guides/umrah-budget-breakdown/index.html:145` — "Our travel assistants answer within minutes"
- **5. Current condition:** The copy uses 'never', 'ever', 'within minutes' and '24/7' on 70 pages. No page states opening hours or a reply time the owner has confirmed, and the form pages advertise a 'Secure checkout' although payment is by bank transfer or cash.
- **6. Why it is a problem:** An absolute promise is broken by its first exception: a message sent at 2 a.m. and answered at 10 a.m. breaks 'within minutes' and '24/7'. Whether the team meets these promises today is not known; the owner must say. 'Secure checkout' describes something the site does not have.
- **7. Recommended solution:** Replace each absolute with what the team does and when. Examples: 'We check every document before filing, so your application is not held up by a missing paper.' 'We reply on WhatsApp during office hours, <hours>, usually within <time the owner can stand behind>.' 'Pay by bank transfer or cash. No card payments online.' in place of 'Secure checkout'. 'Your enquiry gets a reference number' only once the form really issues one (A15-14). Owner to supply the real reply time and hours.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Promises the team keeps every time build more trust than bigger promises it sometimes breaks.
- **10. Expected technical or SEO benefit:** Removes claims that could be challenged as misleading advertising.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections; 1 added by the skeptic (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Kept separate from the unproven badges (M-013): those are claims about the company, these are promises about service, and the remedy differs: say what the team does and when. 'Secure checkout' on 22 form pages is included because the site has no checkout. The replacement wording needs the real reply time and office hours from the owner (M-072); none may be assumed. Also merged here (3 December): the skeptic's added issue A14-92, the /travel-assistant page's promise of on-ground support, emergency help and 24/7 rebooking, which is the same kind of promise and needs the same answer from the owner.
- **Merged from:** A14-08 (Content Strategy & Copywriting): Absolute promises nobody has checked: 'never delays your visa' (20 pages), 'answer within minutes' (27), '24/7 human support' (22); A14-92 (Content Strategy & Copywriting): /travel-assistant promises on-ground support, emergency help and 24/7 rebooking; package pages promise at most WhatsApp support

### M-172 — The document step takes one passport, one CNIC and one photo however many travellers are booked, and does not say whose

- **1. Issue:** The document step takes one passport, one CNIC and one photo however many travellers are booked, and does not say whose
- **2. Affected page or component:** Step 2 of /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7 and of all 19 /apply-visa/<country> pages
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Playwright on the local copy at 390x844 (verifier script agents/15v/v15_multitrav.cjs, 3 Dec 2026). Booking form with 'Number of travelers' set to 4: the summary showed 'Travelers x 4 ... Total payable PKR 1,140,000', and step 2 still offered exactly three upload boxes, 'Passport-size photograph', 'Passport (front page scan)' and 'CNIC (front & back)'. None accepts more than one file (input.multiple is false on all three; giving the passport box two files was refused by the browser with 'Non-multiple file input can only accept single file'). The step's text does not mention travellers at all, and with one file in each box the form went on to the payment step. The form opens with travellers pre-set to 2. /apply-visa/uae with travellers set to 3: five single-file boxes, again no word about the other travellers. 'CNIC front & back' is two sides of a card in one single-file box on both forms. On the visa form every listed paper counts as missing until uploaded (group-e.js line 250-257), including 'Hotel booking & air ticket (we can arrange)' and the bank statement; the only way past is to tick 'send on WhatsApp instead', which is offered for all papers together. Not in docs/enterprise-audit/register/titles.tsv.
  - `site:book/umrah-economy-15/index.html:161` — "<input type="number" id="bkTravN" value="2" min="1" step="1" inputmode="numeric">"
  - `site:book/umrah-economy-15/index.html:174` — "<input type="file" id="bkPass" accept=".png,.jpg,.jpeg,.webp,.pdf">"
- **5. Current condition:** A family of four chooses 4 travellers, is quoted for four, and is then asked for one passport, one CNIC and one photo. The form does not say whose. It cannot take the other three, and it lets the booking through with one. A CNIC has two sides but the box takes one file. On the visa form a visitor who has a passport and photo ready but no hotel booking yet cannot continue with what he has, although the label says the agency can arrange it.
- **6. Why it is a problem:** Most Umrah and visa customers travel as a family. At the documents step they must guess: upload the father's passport only, stop and ask on WhatsApp, or give up. Staff then receive a 'complete' booking for four people with papers for one and must chase the rest, which is the work the form was meant to save. How many visitors stop at this step is not measured (no analytics).
- **7. Recommended solution:** Smallest change, wording only: under the step heading say what is wanted, for example 'Upload the lead traveller's documents here. Send the other travellers' documents on WhatsApp after you submit', and ask for the CNIC as two photos or say 'both sides in one photo'. Better: let each box take several files (one per traveller) and show the count against the number of travellers. On the visa form mark 'Hotel booking & air ticket' and other 'we can arrange' papers as optional. Keep the 600 KB limit per file and the existing WhatsApp alternative. Wording and layout are visible, so the owner approves them first.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Families can finish the form without stopping to ask, and staff get a booking whose papers match the number of travellers.
- **10. Expected technical or SEO benefit:** Saved bookings carry the right set of documents; fewer half-complete records to chase.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the conversion skeptic and run on the local copy. Kept separate from the 600 KB limit (M-006): a different cause. The wording-only remedy is accepted first (the lead traveller's papers here, the others on WhatsApp; visa papers 'we can arrange' marked optional). Boxes that take several files change what is saved and wait for the storage decision (M-107).
- **Source:** A15-91

### M-173 — The Umrah booking form never asks the month, departure city or room type that set the price, yet shows a 'Total payable'

- **1. Issue:** The Umrah booking form never asks the month, departure city or room type that set the price, yet shows a 'Total payable'
- **2. Affected page or component:** /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7 (step 1, the booking summary and the confirmation screen); the booking record staff receive
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** Playwright on the local copy at 390x844 with an in-memory stand-in for the database (verifier script agents/15v/v13_bookfields.cjs, 3 Dec 2026). Step 1 of /book/umrah-economy-15 shows four boxes only: Package, Number of travelers (pre-set to 2), Email (optional), WhatsApp number. The 'Preferred travel dates (optional)' boxes exist in the page but are hidden for Umrah packages (computed display 'none'; main.js line 156 shows them only for tours). There is no box for departure city, room sharing, adults and children, or free-text notes. The summary shows 'Total payable PKR 570,000' and the confirmation screen shows 'Amount: PKR 570,000'; neither the payment step nor the confirmation says whether to transfer the whole amount or a deposit. The record written on Submit (cash path, so no receipt) held: packageId umrah-economy-15, travelers 2, totalPkr 570000, customerName equal to the phone number, notes null, checkIn null, checkOut null. The package page states that the price depends on exactly the things the form does not ask. This is a different point from A15-07 (receipt demanded before a quote): it is about what the form fails to collect.
  - `site:book/umrah-economy-15/index.html:155` — "<div class="field" id="bkDatesField" style="display:none"><label>Preferred travel dates (optional)</label>"
  - `site:assets/js/main.js:156` — "$('bkDatesField').style.display=p.kind==='tour'?'block':'none';"
- **5. Current condition:** A visitor books 'Economy Umrah' for two, is shown 'Total payable PKR 570,000' and submits. Staff receive a phone number, a package name, a head count and that total. They do not know the month, the city the family flies from, or the room they want, so the first WhatsApp message from staff has to ask what the form could have asked, and the figure the customer was shown cannot be the confirmed price.
- **6. Why it is a problem:** The form looks like a booking but gives staff less than the trip planner does (the planner saves month, nights, adults, children, city and budget). The reply is slower because it starts with questions, and a customer who was shown a 'Total payable' may feel misled when the confirmed price differs. Whether to keep the form this short is a business choice: the code notes that the owner asked for no name field.
- **7. Recommended solution:** Owner decision. Option A (keeps the form short): add two tap-only choices to step 1, travel month and departure city, both already used by the trip planner and the Enquire sheet, and show the hidden 'Preferred travel dates' box for Umrah as well. Option B: leave the fields and change the wording so no figure reads as final: 'Estimate from PKR 570,000 — confirmed on WhatsApp before you pay'. In both cases say on the payment step how much to transfer now (full amount or deposit), as the owner decides. Do not change any price. The extra answers can go into the notes field the booking record already has (it is saved empty today); check that the staff console shows that field before relying on it.
- **8. Priority:** Medium — Recommendation
- **9. Expected business benefit:** Staff can answer a new booking with a confirmed price in the first message, and customers are not surprised by a different figure.
- **10. Expected technical or SEO benefit:** Booking records carry the travel month and city (in the existing notes or date fields), so leads can be sorted and quoted without a round of questions.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the conversion skeptic, correctly as a recommendation. Related to M-005 but with a different remedy: there a payment choice is missing, here the questions that fix the price are. The owner chooses between two tap-only questions and softer wording ('estimate from'), and says how much is to be transferred at this step. No price changes either way, and the extra answers go into the existing notes field, so the saved record keeps its shape.
- **Source:** A15-92

### M-174 — The security rules, the API and the deploy notes assume staff sign in with Google; the console offers only email and password

- **1. Issue:** The security rules, the API and the deploy notes assume staff sign in with Google; the console offers only email and password
- **2. Affected page or component:** Staff console sign-in (lib/features/admin/admin_screen.dart), staff account creation (admin_staff.dart), firestore.rules verifiedEmail(), server/app.js staff checks, docs/COOLIFY-DEPLOY.md
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** Read from code; I did not sign in. The console's sign-in calls signInWithEmailAndPassword (admin_screen.dart line 230). A search of lib/ for GoogleAuthProvider, signInWithPopup, signInWithRedirect and google_sign_in finds nothing, and pubspec.yaml lists firebase_auth only. New staff logins are created from the Staff screen with createUserWithEmailAndPassword and a generated temporary password (admin_staff.dart lines 33-62). The database rules and the API accept a staff identity only when the email is verified (firestore.rules lines 26-29; server/app.js lines 726 and 740-743), and both explain it with 'Staff sign in with Google, which sets it true on every token' (rules lines 22-24; app.js line 739). The API's refusal message is 'email not verified — sign in with Google' (lines 742, 1152 and 1398). docs/COOLIFY-DEPLOY.md line 177 also says sign-in uses a Google-style popup. An account created with a password is not verified. No code under lib/features/admin sends a verification email; the only call is on the customer /account page (lib/features/account/account_screen.dart lines 118 and 240). The likely route by which staff become verified today is the 'Send password-reset email' button (admin_staff.dart lines 257-269), because completing a reset link verifies the address in Firebase; I could not test that.
  - `console:lib/features/admin/admin_screen.dart:230` — "await FirebaseAuth.instance.signInWithEmailAndPassword("
  - `console:firestore.rules:23` — "by a client. Staff sign in with Google, which sets it true on"
- **5. Current condition:** Staff enter the console with an email and a password. The security checks behind it were written on the belief that they use Google sign-in. A new staff login created from the Staff screen is refused by the database and the API until its email is verified, the console has no button for that, and the message staff would see tells them to do something the console cannot do.
- **6. Why it is a problem:** Three practical effects. A newly added member of staff may be unable to work until someone discovers the password-reset trick. The master logins and every staff login are protected by a password alone, with no second step, while the written security notes (and A17-11's advice to use Google 2-step verification) assume otherwise. And any change made on the Google assumption, such as switching off Email/Password sign-in as A17-09 suggested, would lock every member of staff out.
- **7. Recommended solution:** Owner decision, then a small developer job. Either (a) add 'Sign in with Google' to the console and keep email and password as a fallback, which makes the existing rules and messages true; or (b) keep email and password, and make it work properly: after creating a staff login, send the verification or password-set email automatically, show an unverified user a clear 'check your inbox' screen with a resend button, and change the three API messages. In both cases correct the comments in firestore.rules and server/app.js and line 177 of docs/COOLIFY-DEPLOY.md, and ask the owner whether any staff member is currently unable to sign in. Consider Firebase multi-factor sign-in for the two owner logins.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** New staff can start work on day one, and the owner knows what really protects the console.
- **10. Expected technical or SEO benefit:** Sign-in code, rules, API messages and documentation agree; later security changes are made on the true model.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the security skeptic, read from code; nobody signed in. It corrects advice elsewhere in this report: Google 2-step verification does not protect the console (M-103), and switching off email-and-password sign-in would lock every member of staff out (M-100). The owner chooses: add Google sign-in, or keep passwords and make the verification email work. Whether any new member of staff is locked out today only the owner can say.
- **Source:** A17-91

### M-175 — Typing any customer's mobile number into Track shows their hotel, city, price and flight dates; no second fact is asked for

- **1. Issue:** Typing any customer's mobile number into Track shows their hotel, city, price and flight dates; no second fact is asked for
- **2. Affected page or component:** /track on the public site (assets/js/mf-track.js); GET /trackRequest on the API (server/app.js); functions/track.js; SECURITY.md
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** Read from code; I did not call the live endpoint. The Track page sends either ?ref= or ?phone= (mf-track.js lines 105-106). With a phone number alone, trackByPhone returns the most recent request for those last nine digits (functions/track.js lines 139-153). The reply is an allow-list with no name, phone or email, as the specialist says, but it does contain the reference, the hotel, the city, the tentative and confirmed price and the approved flight (publicView, lines 113-130): airline, flight number, airports, departure and return dates and times (functions/ticket-extract.js lines 28-35). The server's own comment states the risk: 'A hit returns the destination city, the hotel, the sanitised flight, the price and the booking reference' and 'This RAISES THE COST; it does not make the endpoint private' (server/app.js lines 602-620). The only brake is 30 lookups a minute per address (line 628), and that address may be Cloudflare's rather than the visitor's (A17-13). SECURITY.md lines 57-60 record this as an open owner decision with a written proposal (docs/PROPOSALS/TRACKER-PROPOSAL.md). The specialist's report lists the Track page as a strength and says it 'gives away nothing personal'; that is true of names and numbers, not of travel plans.
  - `console:server/app.js:602` — "And the answer is not nothing. A hit returns the destination"
  - `console:server/app.js:616` — "This RAISES THE COST; it does not make the endpoint private. A"
- **5. Current condition:** Anyone who knows a customer's mobile number (a relative, a neighbour, a rival agent, someone holding a marketing list) can type it into the Track page and read where that customer is going, which hotel, what they were quoted and on which dates and flights they leave and return. No second fact is asked for.
- **6. Why it is a problem:** For an Umrah or family trip this tells an outsider exactly when a home will be empty and what the family paid. It also sits badly beside the privacy page's promise that information is shared only with the partners needed to deliver the booking (A17-06). The developers saw this and left it for the owner; the audit should put the question in front of him rather than record the page as finished.
- **7. Recommended solution:** Owner decision, using docs/PROPOSALS/TRACKER-PROPOSAL.md. The lightest option that keeps 'I lost my reference' working: a phone-only lookup returns the progress stage and the reference only ('Booking confirmed', MF-REQ-...), and the hotel, price and flight are shown only when the reference and the phone number are entered together. The reply's shape stays the same with fewer fields filled, so the page keeps working; the Track page wording needs one line explaining it. Add a Cloudflare rate-limit rule on /trackRequest (A17-13) either way.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Customers' travel dates and prices are no longer readable by anyone who has their number; the privacy promise becomes true.
- **10. Expected technical or SEO benefit:** The per-address limit stops being the only protection for personal travel data.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the security skeptic, read from code; the live lookup was not called. The developers recorded this risk in the code and left it for the owner. Kept at Medium on the skeptic's judgement: no name or number is returned and lookups are limited to 30 a minute. It should be settled before the Track page is promoted further, and it sits badly beside the privacy page (M-052). Accepted remedy: a phone-only lookup shows the stage and the reference; hotel, price and flight need reference and phone together.
- **Source:** A17-92

### M-176 — A stranger can make Track tell any customer 'This request was cancelled', or show a made-up confirmed booking for any number

- **1. Issue:** A stranger can make Track tell any customer 'This request was cancelled', or show a made-up confirmed booking for any number
- **2. Affected page or component:** firestore.rules (hotelRequestStatus create); functions/track.js (trackByPhone); the /track page
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** Read from code and run locally; nothing was sent to the live database. The Track page reads a mirror collection, hotelRequestStatus. Anyone may create a record in it: the rule checks only that the field names are among status, hotel, city, updatedAt and phoneKey (firestore.rules lines 337-338). It does not check the values, the record's id or that a real request exists. A17-03 cites this rule as the good pattern; the name list is not enough. A phone lookup takes up to five records with that phone key and returns the one with the latest updatedAt (functions/track.js lines 139-152), a text field the creator sets. I ran the real trackByPhone function against an in-memory stand-in holding one genuine record (PAYMENT_PENDING) and one record of the kind the rule admits (status CANCELLED, updatedAt in 2099, the same phone key): it returned the forged one, with 'customerStatus: Cancelled, cancelled: true' (scratchpad/agents/17v/track_forged_mirror.cjs). The Track page then shows 'This request was cancelled. Nothing is booked and no payment is due.' (mf-track.js lines 145-147). With status CONFIRMED it would show the stranger's hotel text and 'Booking Confirmed' for a number that never booked. Text is escaped, so no script can be injected, and prices cannot be forged (those field names are refused). The server already repairs a forged record that sits on a real request's own number (functions/request-fanout.js lines 1346-1394); a record under any other id is never looked at.
  - `console:firestore.rules:337` — "allow create: if request.resource.data.keys().hasOnly("
  - `console:firestore.rules:338` — "['status', 'hotel', 'city', 'updatedAt', 'phoneKey']);"
- **5. Current condition:** The page customers are sent to after every booking ('track your request') will repeat whatever status a stranger has written for a phone number, on the company's own website.
- **6. Why it is a problem:** A customer who has paid and then reads 'cancelled, nothing is booked' on the official site will panic or dispute the payment. The opposite case helps a fraudster: 'check the official MavensFLY site with your number, your booking is confirmed, now pay the balance into this account'. It needs a deliberate, targeted act, so the likelihood is low, but the cost is one database write and the fix is small.
- **7. Recommended solution:** Two small changes in the console repository, no visible change. (1) In functions/track.js return a mirror record only if the server or staff have marked it, for example a field such as 'server: true'; the public create rule already refuses any field name outside its list, so a stranger cannot set the mark. Do it in this order or genuine lookups will stop working: first make reconcileMirror stamp the mark on every request it checks (today it writes only when something differs), stamp it in the booking mirror and the staff desk's writes, and run a one-off job that marks the existing records; only then make the tracker require it. (2) In firestore.rules tighten the public create: the id must match the request-number pattern, status must be one of the values the form itself writes, and each field must be a short string. The new static site does not write this collection at all (only the old storefront form and the staff desk do), and the server creates a missing mirror on first touch, so once the old storefront is retired the public create can be removed. Add a case to tool/rules/track.test.mjs. Publishing the rules depends on A05-10.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** The Track page can be trusted: it only ever repeats what staff or the server recorded.
- **10. Expected technical or SEO benefit:** Closes the remaining write path into the public tracking mirror; the tracker no longer trusts client-written records.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the security skeptic and demonstrated against a local stand-in, never the live database. Kept separate from the open form writes (M-029): another collection and another fix, in the lookup code as well as the rules. Ruled Medium: it needs a deliberate attacker who knows a customer's number. The order of the fix matters (mark the genuine records first, then filter on the mark), or real lookups stop working; test it on staging.
- **Source:** A17-93

### M-181 — 15 destination guides link '<Country> visa for Pakistanis' to the general Visas page, not to the country page the link names

- **1. Issue:** 15 destination guides link '<Country> visa for Pakistanis' to the general Visas page, not to the country page the link names
- **2. Affected page or component:** /destinations/abu-dhabi, /baku, /bangkok, /cairo, /cappadocia, /doha, /dubai, /istanbul, /kuala-lumpur, /langkawi, /london, /paris, /phuket, /singapore, /switzerland (the link 'Visa: …' near the end of each page); the 11 country pages they should reach: /visas/uae, /turkey, /united-kingdom, /schengen, /france, /azerbaijan, /thailand, /malaysia, /singapore, /egypt, /qatar
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08)
- **4. Actual evidence:** Counted on 3 Dec 2026 from evidence/inventory.json (pages[*].anchors) and confirmed by grep over the site files. 19 destination pages end with a line 'Visa: <country> visa for Pakistanis'. On the four Saudi pages (Makkah, Madinah, Jeddah, Taif) the link goes to the right page, /visas/saudi-arabia-umrah. On the other 15 the link text names one country's visa - 'United Arab Emirates (Dubai) visa for Pakistanis', 'Turkey visa for Pakistanis', 'United Kingdom visa for Pakistanis' and so on - but the address is the general /visas page. grep: 15 files contain a link to /visas whose text ends 'visa for Pakistanis'; no file under /destinations links to any /visas/<country> page other than the Saudi one. Every one of the 11 country pages named exists (folder check) and uses almost the same words as its title, e.g. 'UAE (Dubai) Visa for Pakistanis 2026 | MavensFly'. inventory.json shows /visas/uae, /visas/turkey and /visas/united-kingdom with 0 links from any page. The destination pages themselves can be reached from the home page, so these 15 links are the shortest existing route to the visa pages. The /visas page the customer lands on today offers only 'Enquire on WhatsApp' for those countries (A08-02). Related: A08-01, A07-01 and A07-02 report that the country visa pages cannot be reached; none of them reports these 15 mis-aimed links.
  - `site:destinations/dubai/index.html:174` — "<a href="/visas" style="font-weight:700;color:var(--ink800)">United Arab Emirates (Dubai) visa for Pakistanis</a>"
  - `site:destinations/istanbul/index.html:172` — "<a href="/visas" style="font-weight:700;color:var(--ink800)">Turkey visa for Pakistanis</a>"
- **5. Current condition:** A reader of the Dubai guide taps 'United Arab Emirates (Dubai) visa for Pakistanis' and arrives at a list of 20 countries with a WhatsApp button, not at the Dubai visa page with its fee table and documents. The country visa pages get no link from the pages most closely related to them.
- **6. Why it is a problem:** The words of a link tell both the customer and Google what the page behind it is about. Here 15 links describe one page and open another, so the visa pages - which the report rightly calls substantial - receive neither visitors nor that signal, while the reader is left one step short of the answer.
- **7. Recommended solution:** Change the address of each of the 15 links to the page its text names: Dubai and Abu Dhabi to /visas/uae; Istanbul and Cappadocia to /visas/turkey; London to /visas/united-kingdom; Paris to /visas/france; Switzerland to /visas/schengen; Baku to /visas/azerbaijan; Bangkok and Phuket to /visas/thailand; Kuala Lumpur and Langkawi to /visas/malaysia; Singapore to /visas/singapore; Cairo to /visas/egypt; Doha to /visas/qatar. The link text stays as it is. Do it together with A08-02, and after the owner has said which fee on each visa page is the real one (A08-11, A19-07), because this sends readers to those fee tables. No new page and no new wording is needed.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Readers planning a trip to Dubai, Turkey, the UK or Thailand reach the visa page with the fee and documents in one tap instead of a list and a WhatsApp button.
- **10. Expected technical or SEO benefit:** Eleven country visa pages that have few or no links gain links from closely related pages, with link text that matches their titles.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 3, small repairs)
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Found by the skeptic re-checking the keyword specialist. A link repair: the words on the page do not change, only where the link goes, so it needs no approval to prepare. Each of the 15 target pages must be confirmed to exist before the address is changed.
- **Source:** A08-91

### M-183 — Trip planner says 'Plan received' whether or not the plan was saved

- **1. Issue:** Trip planner says 'Plan received' whether or not the plan was saved
- **2. Affected page or component:** /plan (last step)
- **3. Responsible specialist:** Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Not from the re-check of this specialist: found on 3 December 2026 by the independent forms reviewer of release 1 (script review/forms/t8_plan_track.cjs in the scratch folder, saves simulated, same on today's site and on the release): with the save refused, the last step still shows 'Plan received' and 'Our specialist is reading your brief now'. The Chief Auditor confirmed it in the code: the save is started and its result is never used, and the confirmation is fixed text in the page. The planner also opens WhatsApp with the plan written out; if the visitor does not send that message and the save failed, staff receive nothing.
  - `site:assets/js/mf-plan.js:120` — "MF.plan.submit();"
  - `site:plan/index.html:251` — "<h2>Plan received</h2>"
- **5. Current condition:** After the last step the visitor reads 'Plan received. Our specialist is reading your brief now.' This is shown even when the save to the staff console failed, and before WhatsApp has been sent.
- **6. Why it is a problem:** It is the same fault as the booking form had (approval pack A6), in a milder form because WhatsApp opens as well: a visitor can be told the plan was received when nobody at MavensFLY has it.
- **7. Recommended solution:** Use the three states built for the booking form: 'Sending your plan…' until the save answers, 'Plan received' only after it, and if the save fails say so and keep the WhatsApp button as the way to send the plan. The words are new for customers, so they need the owner's approval.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** No visitor believes a plan was received when it was not; staff are not asked about plans they never got.
- **10. Expected technical or SEO benefit:** One sending-state helper shared by booking, visa and planner; the result of the save is used.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Fixed; live since 4 December 2026 (release 4, design round 2 C6): the planner says 'Plan received' only after the plan is saved; if the save fails it says 'We could not send your plan' and points to the WhatsApp button, which carries the whole plan
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Found by the independent forms reviewer of release 1 and confirmed in the code by the Chief Auditor. The remedy re-uses the sending state built for the booking form (approval pack A6); its words on screen are new, so they need the owner's approval.
- **Source:** AQC-96

### M-184 — On desktop, reading text runs 100 to 160 characters a line on 96 of 167 pages, including every guide and policy page

- **1. Issue:** On desktop, reading text runs 100 to 160 characters a line on 96 of 167 pages, including every guide and policy page
- **2. Affected page or component:** Desktop and laptop widths. All 26 guide pages, the 4 /info policy pages, /faqs, 20 of the 21 /umrah-packages pages (all but the hub), the 9 /services pages, the 12 /travel-agency-in-<city> pages, /about, /umrah-cost-from-pakistan, /ramadan-umrah-packages-2027, /destinations/baku, /news; and one short note on each of the 19 /apply-visa pages
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Measured by the checker on the local copy at 1440 x 900 on 3 Dec 2026 (script v3.cjs in the 04v scratch folder; analytics blocked, nothing clicked). For every text block of two lines or more outside the hero I measured the real width of the text and worked out how many characters fit on a full line. Of 208,869 characters of multi-line body text on the 167 real pages, 48% sit in blocks that run past 90 characters a line and 25% past 110. On 96 pages more than half of the body text is past 90 (77 pages if the 19 /apply-visa pages, which carry only one 200-character note each at 103 a line, are left out). Guides: the text column is 802 px at 15.5 px, 115 to 119 characters a line on all 26. Policy pages: 129 in the notice box. /faqs answers: 117. Notes that span the full 1,112 px content width: 150 on /umrah-cost-from-pakistan, 161 on /ramadan-umrah-packages-2027, 163 on /umrah-packages/karachi and /umrah-packages/lahore. For comparison /hajj-packages and the package pages stay at 85 to 91. The specialist's A04-04 measured only the paragraph inside the photo banner; A16-14 reports 85 characters at tablet width. Comfortable reading is usually put at 45 to 75 characters a line.
  - `site:assets/css/site.css:502` — ".read-sec p{font-size:15.5px;color:var(--text2);line-height:1.7}"
  - `site:assets/css/site.css:499` — ".article-wrap{max-width:860px;margin:0 auto}"
- **5. Current condition:** Text boxes are sized to the layout, not to the reader. Guides and policy pages put 15.5 px text in an 800 px column; notes and introductions on city, cost and Ramadan pages run the full width of the page. On a laptop the eye has to travel up to 1,100 px to find the next line.
- **6. Why it is a problem:** Guides and policies are the pages people actually read, and long lines make small text tiring and easy to lose your place in. It is one of the quickest tells between a template and a designed site, and the proposed design system (A04-14) sets a line limit only for the introduction sentence, not for body text.
- **7. Recommended solution:** Add one reading-width rule to the stylesheet and the design system: body paragraphs and list items no wider than about 68 characters (max-width:68ch) inside guides, policy pages, FAQ answers and any full-width note; keep cards and tables at their present widths. On guides either narrow the article column to about 680 px or raise the text to 17 px. No wording changes. Show the owner before-and-after desktop screenshots of one guide, one policy page, /faqs and /umrah-packages/lahore.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Guides, policies and price notes become comfortable to read on a laptop, which is where longer research and family decisions tend to happen.
- **10. Expected technical or SEO benefit:** One rule in the stylesheet; gives the design system a body-text measure it currently lacks.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the skeptic who re-checked the visual design specialist. It has its own cause and a one-rule remedy, so it stands alone. A visible change on 96 pages: it belongs in the next design round, shown today beside proposed.
- **Source:** A04-91

### M-185 — Health guide names 'the two required jabs'; the official Saudi document also requires COVID-19 proof for over-65s and other risk groups

- **1. Issue:** Health guide names 'the two required jabs'; the official Saudi document also requires COVID-19 proof for over-65s and other risk groups
- **2. Affected page or component:** /guides/umrah-health-and-vaccinations (text and hidden summary); the vaccination lines on /visas/saudi-arabia-umrah and /umrah-visa-assistance
- **3. Responsible specialist:** Generative Engine Optimization (Agent 10)
- **4. Actual evidence:** The specialist confirmed that an official Saudi source exists but did not compare the site with it (A10-03). I did, on 3 Dec 2026. Source: the Saudi Ministry of Health PDF at https://www.moh.gov.sa/en/HealthAwareness/Pilgrims-Health/Documents/Health-Regulations-Umrah-EN.pdf (status 200, 313,737 bytes, headed 'Health Requirements and Recommendations for Travelers to Saudi Arabia for Umrah - 1447H (2026)'; text extracted with pdftotext, saved as moh.txt in my scratch folder). What matches the site: section 1.1, meningococcal ACYW vaccine 'received within the last 5 years and at least 10 days prior to arrival' (conjugate) or 'within the last 3 years' (polysaccharide); section 1.2, Pakistan is on the polio list and needs 'At least one dose of bivalent oral polio vaccine (bOPV) or inactivated polio vaccine (IPV)', recommended 'within the previous 12 months and administered not less than 4 weeks prior to arrival'. The guide repeats all of this correctly. What is missing: section 1.4, 'Coronavirus (COVID-19)', under the heading 'Required vaccines', says people intending to perform Umrah who are 'age over 65 years, pregnant women', or have chronic heart, lung or kidney disease, blood disorders, immune deficiency, cancer or chronic neurological disease are 'required to have proof of vaccine/immunity against COVID-19 before travelling to Saudi Arabia', by one updated dose for the 2025-2026 season, a completed primary series from 2021 to 2024, or laboratory-confirmed recovery in 2025. A search of all 174 HTML files for 'covid' or 'corona' finds 0 files. The guide's sub-heading is 'The two required jabs', and 12 pages mention vaccination, none with a third requirement. Limits: the edition served is 1447H; I found no 1448H edition by search and cannot say whether the rule is unchanged for this season or how airlines in Pakistan apply it. I am not proposing wording for the rule, only that the page and its source disagree today.
  - `site:guides/umrah-health-and-vaccinations/index.html:135` — "The two required jabs, and the things that actually go wrong"
  - `site:guides/umrah-health-and-vaccinations/index.html:141` — "Travellers from Pakistan must also show a polio vaccination certificate"
- **5. Current condition:** The guide tells every reader that two vaccinations are required. The Saudi health ministry's own Umrah document, as served on 3 Dec 2026, lists a third requirement, proof of COVID-19 vaccination or immunity, for older pilgrims, pregnant women and people with long-term illness. Many Umrah customers are in exactly those groups.
- **6. Why it is a problem:** An elderly parent is the typical Umrah traveller. If the rule is enforced and the family relied on this page, the problem appears at the airport. For AI answers the risk is the reverse of what the owner wants: an assistant that compares the page with the official document finds a gap and prefers the official one, or repeats the incomplete version with the company's name on it. It also shows why a 'Sources' link (A10-03) must come with a real check, not just a link.
- **7. Recommended solution:** Before changing any text, the person who files Umrah visas opens the Ministry's current document (and asks the airline desk what is checked at Lahore today) and confirms whether the COVID-19 proof for risk groups still applies this season. If it does: change 'The two required jabs' to wording that does not count them, add one short paragraph for over-65s, pregnant women and people with long-term illness that links to the Ministry's document, and make the same correction in the hidden summary and in the vaccination lines on /visas/saudi-arabia-umrah and /umrah-visa-assistance. If it no longer applies, leave the text and add the source and the date checked. Either way show 'Checked against the Saudi Ministry of Health Umrah requirements, <edition>, on <date>'. Do not copy my reading of the rule onto the site; copy the Ministry's.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Older customers and their families get the complete list before they pay, and the company is not the page that left a requirement out.
- **10. Expected technical or SEO benefit:** The guide, its hidden summary and the two visa pages agree with the official document they cite, with the edition and check date shown.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the skeptic who re-checked the AI-answers specialist, who read the Saudi health ministry's document as served on 3 December 2026. Kept apart from the general finding about unsourced rules because it is a health requirement stated as complete. No text changes until the owner's visa desk confirms what is required this season.
- **Source:** A10-91

### M-186 — Tour pages do not say what the price buys: whether the visa fee is included, the hotel class, the room sharing or the day-by-day plan

- **1. Issue:** Tour pages do not say what the price buys: whether the visa fee is included, the hotel class, the room sharing or the day-by-day plan
- **2. Affected page or component:** /package/baku-tour, /package/dubai-tour, /package/malaysia-tour, /package/thailand-tour, /package/turkey-tour, /package/4-countries-tour
- **3. Responsible specialist:** Content Strategy & Copywriting (Agent 14); Competitor & Market Intelligence (Agent 19)
- **4. Actual evidence:** Read the 'Included' list and the 'Visa for this tour' block on all seven tour pages in /home/user/mavensflyhtml/package. Each tour words the visa differently: Baku 'ASAN e-visa processing assistance (included in the package)', Dubai 'UAE visit-visa processing', Malaysia 'Malaysia e-visa assistance (3–5 working days)', Thailand 'Thailand tourist-visa assistance', Turkey 'Turkey e-visa / sticker visa assistance', 4 Countries 'Visa guidance for all four countries'. None says whether the visa fee itself is inside the from-price. Two pages then print visa prices under the tour: Baku says the e-visa 'is included in the package' and in the next sentence 'Standard PKR 18,000; urgent (3 hours) PKR 26,000 incl. visa fee and service fee'; Dubai lists 'UAE visit-visa processing' as included and then '30-day single-entry approx PKR 20,000–32,000 ... incl. service fee'. The same visas are sold on their own pages at PKR 20,000 (Malaysia), PKR 25,000 (Thailand), PKR 24,000 or 45,000 (Turkey). The 4 Countries tour (Sri Lanka, Thailand, Indonesia, Malaysia, from PKR 475,000) needs up to four visas, promises only 'guidance', gives no nights per country, and its text describes only the Malaysia and Thailand visas; Sri Lanka appears on no visa list. The Maldives page is clear ('Free 30-day visa on arrival'). Not reported by another specialist (searched all reports for these phrases).
  - `site:package/baku-tour/index.html:164` — "and is included in the package. Standard PKR 18,000; urgent (3 hours) PKR 26,000 incl. visa fee and service fee"
  - `site:package/dubai-tour/index.html:167` — "<li>UAE visit-visa processing</li>"
- **5. Current condition:** A reader of a tour page cannot tell whether a PKR 235,000 Thailand tour includes the PKR 25,000 visa, or whether the Baku visa is free with the tour or PKR 18,000 on top. On the four-country tour the difference could be four visa fees per person.
- **6. Why it is a problem:** The tour price is the figure a family multiplies by the number of travellers. If the visa turns out to be extra, the quote on WhatsApp is higher than the page, which is the outcome the site promises to avoid ('the price we quote is the price we confirm').
- **7. Recommended solution:** Owner to say, tour by tour, whether the visa fee is inside the from-price. Then use one wording on all seven pages: either 'Visa fee included' or 'Visa not included: PKR <fee> per person, see <country> visa', with a link to the country visa page. Remove the visa price list from under the Baku and Dubai tours if the visa is included, or move it to 'Not included' if it is not. On the 4 Countries tour, add the nights in each country and name which visas are needed and who pays for them.
- **8. Priority:** Medium — Verified problem
- **9. Expected business benefit:** Tour quotes match the page, so fewer enquiries end at the moment the visa cost is added.
- **10. Expected technical or SEO benefit:** One inclusion wording across seven pages; the visa price lives on one page per country.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 2 added by the skeptic (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two issues added by skeptics (content and competitors) merged by the Chief Auditor: both say a reader of a tour page cannot tell what the price covers. The rival price comparison in A19-92 is a recommendation, not a measured fault; severity follows the verified issue. Every remedy needs facts from the owner, tour by tour.
- **Merged from:** A14-91 (Content Strategy & Copywriting): Six tour pages list visa 'assistance', 'processing' or 'guidance' as included but never say whether the visa fee is in the tour price; A19-92 (Competitor & Market Intelligence): Tours were not compared: Baku and Dubai prices match rivals, Turkey is 83% above one displayed price, and no tour page states a hotel class

## Low priority (41)

### M-110 — Keyboard and screen-reader gaps: closed pop-up panels are still reachable, open panels do not hold focus, errors are not announced

- **1. Issue:** Keyboard and screen-reader gaps: closed pop-up panels are still reachable, open panels do not hold focus, errors are not announced
- **2. Affected page or component:** All 168 pages (enquiry and install panels); all forms
- **3. Responsible specialist:** UI/UX (Agent 03); Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Local keyboard test at 1440 px (scratchpad/agents/03/t10_keyboard.cjs, logs/t10_keyboard.log): the home page has 62 Tab stops; the last six are inside the two closed panels and are off-screen (y = 1056–1378 on a 900 px screen) — three menus, 'Check options', 'Close' and 'Not now' — on a screen size where those panels cannot even be opened. With the enquiry panel open, focus stays on the button behind it and Tab walks into the page underneath, although the panel is marked aria-modal. There is no 'skip to content' link (crawl.json: 0 of 168 pages). Error messages carry no aria-invalid, aria-describedby or alert role (logs/t02_umrah.log). Desktop menu items do not mark the current page. Automated check in evidence/SWEEP.md: heading levels skip on 80 pages; a scrolling table is unreachable by keyboard on 3 pages. What is already right: a clear 3 px focus outline everywhere, a visible label on every field, and text contrast (see strengths). Screenshot: scratchpad/agents/03/shots/proof-22-desktop-focus-is-inside-a-hidden-panel.jpg (focus is on a control that is not on screen). Correction from the independent re-check: Replace 'on a screen size where those panels cannot even be opened' with: 'on a screen size where the enquiry panel has no visible opener (the install panel can still be opened from the footer link "Get the app ↓")'. Tab stops counted: 61-62.
  - `site:index.html:466` — "<div class="sheet" id="enquirySheet" role="dialog" aria-modal="true" aria-labelledby="enquirySheetTitle">"
  - `site:assets/css/site.css:196` — ".sheet{position:fixed;left:0;right:0;bottom:0;z-index:130;background:#fff;border-radius:20px 20px 0 0;box-shadow:var(--shadow-e3);max-width:640px;margin:0 auto;"
- **5. Current condition:** A person using a keyboard loses the focus marker for six key presses at the end of every page, and a screen-reader user hears two hidden forms on every page and is not told when a form field is wrong.
- **6. Why it is a problem:** Older customers and people with weak eyesight or motor difficulty are a real part of the Umrah market. These are inexpensive fixes that also make the site more robust.
- **7. Recommended solution:** Mark closed panels as hidden to assistive technology (the 'inert' attribute). When a panel opens, move focus into it, keep it there, and return it on close. Add a 'Skip to content' link, aria-current on the active menu item, role="alert" on error text, and repair heading levels (footer headings should not be the first h4 after an h1).
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** The site works for customers who rely on a keyboard or a screen reader.
- **10. Expected technical or SEO benefit:** Fixes the focus-order and error-identification problems found in testing (WCAG 2.2 criteria 2.4.3 and 3.3.1).
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections; 1 added by the skeptic (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Downgraded from Medium: the lab accessibility scores are 98 to 100 and these are refinements. Announcing errors comes free with M-009. The QC skeptic adds that pressing Enter does nothing on step 1 of the booking and visa forms, although it works on Track. Merged as part of the same keyboard pass; Enter must never trigger the final Submit.
- **Merged from:** A03-22 (UI/UX): Keyboard and screen-reader gaps: closed pop-up panels are still reachable, open panels do not hold focus, errors are not announced; AQC-92 (Chief Auditor QC: functional flow testing): Pressing Enter in the booking and visa forms does nothing: no step change and no message

### M-111 — A dozen small clarity and interaction defects: unlabelled Ramadan prices, a 'tap to copy' that does not copy, a menu that stays open

- **1. Issue:** A dozen small clarity and interaction defects: unlabelled Ramadan prices, a 'tap to copy' that does not copy, a menu that stays open
- **2. Affected page or component:** Home page, /book/ success screen, bank details on /book/ and visa forms, /plan, /umrah-packages
- **3. Responsible specialist:** UI/UX (Agent 03); Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** 1) Home page Ramadan block shows two price ranges with no labels saying what each is. 2) The booking success screen says 'tap the reference to copy it'; tapping only selects the text, there is no copy action on it (scratchpad/agents/03/logs/t04_submit.log; the 'Copy reference' button does work). 3) Bank account titles break in the middle of a word on phones, e.g. '(SMC-PRI / VATE)', because of a break-anywhere rule (scratchpad/agents/03/shots/m-umrahvisa-form-step3.jpg). 4) Trip planner: 'Continue' is greyed out until a choice is made and the explanatory messages can never appear; on step 5 with only a name typed the button stays grey with no reason given; the last screen says 'If WhatsApp did not open automatically' but nothing ever opens it (scratchpad/agents/03/logs/t07_forms.log: no window opened). 5) The home page link 'How payment works →' jumps to the office photo; the payment box lands at y = 743 on an 844 px screen, at the bottom bar (scratchpad/agents/03/logs/t11_home.log). 6) Package cards on /umrah-packages state the length twice ('15 DAYS · MAKKAH + MADINAH' then '15 days'). 7) The 'no results' message on /umrah-packages says tours 'are listed without a fixed length', which is not true of any tour.
  - `site:index.html:304` — "<span class="pill num">PKR 450,000 – 650,000</span>"
  - `site:book/umrah-economy-15/index.html:219` — "tap the reference to copy it, or use the button below."
- **5. Current condition:** Each is minor alone. Together they are the small moments where a visitor pauses and wonders whether the page is right.
- **6. Why it is a problem:** On a site that asks for passports and bank transfers, small inaccuracies cost trust out of proportion to their size.
- **7. Recommended solution:** Label the Ramadan ranges (for example 'Economy' and 'Premium'); make a tap on the reference copy it, or drop the sentence; break account titles only at spaces; keep the planner button active and show the message when a choice is missing; change the last planner line to 'Tap below to send your plan on WhatsApp'; link 'How payment works' to the payment box itself; show the length once per card; correct the 'no results' sentence.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Fewer small doubts along the way.
- **10. Expected technical or SEO benefit:** Removes dead error text and a misleading instruction.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists' lists of minor defects (seven and five) are kept as one polish item; none blocks an enquiry.
- **Merged from:** A03-26 (UI/UX): Seven small clarity defects: unlabelled Ramadan prices, a 'tap to copy' that does not copy, a bank title split mid-word, and others; AQC-08 (Chief Auditor QC: functional flow testing): Five small interaction defects: menu stays open on an outside tap, stale enquiry message, planner step scrolled out of view

### M-112 — Track result uses hotel-desk wording ('tentative rate... confirming this with the supplier') that will confuse someone who booked a package

- **1. Issue:** Track result uses hotel-desk wording ('tentative rate... confirming this with the supplier') that will confuse someone who booked a package
- **2. Affected page or component:** /track result screen for package and visa bookings
- **3. Responsible specialist:** UI/UX (Agent 03)
- **4. Actual evidence:** Local test with a pretend answer from the tracking service (scratchpad/agents/03/t07_forms.cjs, logs/t07_forms.log; the real service was not contacted): for a booking shaped the way functions/booking-track-mirror.js in this repository describes (package title in the 'hotel' field, total in the tentative-rate field) the page shows 'Economy Umrah — TENTATIVE RATE — being finalized — PKR 570,000 — Our hotel desk is confirming this with the supplier. Booking opens once the final rate is locked.' Not checked on the live site (live submissions are not allowed in this audit). The other Track states are good (see strengths).
  - `site:assets/js/mf-track.js:164` — "Our hotel desk is confirming this with the supplier. Booking opens once the final rate is locked."
- **5. Current condition:** The wording was written for hotel requests. A customer who has paid for an Umrah package and uploaded a receipt would read that the rate is 'tentative' and that 'booking opens' later.
- **6. Why it is a problem:** The tracking page should calm a customer who has paid, not make them doubt the booking.
- **7. Recommended solution:** When the tracked item is a package or visa booking, say 'We have your booking and payment receipt. Our team is checking it — you will get a WhatsApp confirmation.' and show the amount as 'Amount on your booking'.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** Fewer worried messages after payment.
- **10. Expected technical or SEO benefit:** Track wording keyed to the kind of request.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Tested with a simulated answer, not the real service. Do after M-045 is settled.
- **Source:** A03-27

### M-113 — If the page script does not load, the menu button and every form go dead with no message

- **1. Issue:** If the page script does not load, the menu button and every form go dead with no message
- **2. Affected page or component:** All pages: phone menu button; forms on /, /contact, /hotels, /flights, /group-tickets, /transport, /plan, /track, /book/*, /apply-visa/*
- **3. Responsible specialist:** Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Local copy with JavaScript switched off, 390 px, 13 pages (t12_edge.cjs, out/t12_edge.json, screenshots shots/t12-nojs-mobile-*.png). Good: every page showed its heading and text, 1 to 20 WhatsApp links and 2 to 3 phone links; the bottom bar worked; /umrah-packages still listed its 10 packages; the package page showed name, price and the Book link. Not good: the menu button did nothing; the home enquiry form reloaded the page as /?service=Umrah+package&duration=15+days&city=Lahore with no answer; the booking page showed step 1 only, 'Continue' did nothing, and no bank details appeared (0 bank cards, they are drawn by script); the planner's first 'Continue' stays greyed out for good, the visa form's 'Continue' does nothing and Track just reloads the page. The only <noscript> block on any page is the Tag Manager frame (index.html line 90), so the visitor is told nothing. Few people switch JavaScript off; the realistic case is main.js failing to arrive on a weak connection.
  - `site:index.html:90` — "<noscript><iframe src="https://www.googletagmanager.com/ns.html?id=GTM-55QKTLFW""
  - `site:index.html:111` — "<button class="burger" id="burger" aria-label="Open menu" aria-expanded="false" aria-controls="mobileNav">"
- **5. Current condition:** The site reads fine without its script, but every button that needs it fails silently.
- **6. Why it is a problem:** A visitor on a poor connection taps 'Check options' or 'Continue', nothing happens, and they assume the site is broken. Low frequency, so low severity.
- **7. Recommended solution:** Add one short <noscript> line near the top of each form: 'This form needs JavaScript. Message us on WhatsApp or call +92 325 7359610', with the links. Give the home and panel forms a real fallback destination (the WhatsApp link) so a plain submit still goes somewhere useful. Keep the static content exactly as it is.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** A visitor on a bad connection is pointed to WhatsApp instead of a dead button.
- **10. Expected technical or SEO benefit:** Graceful fallback for script failure; forms have a meaningful default action.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The content and phone links still show, which is a strength. One fallback line per form is enough.
- **Source:** AQC-09

### M-114 — 25 of 29 phone-number boxes do not offer the visitor's saved number, and no form sets the keyboard's action key

- **1. Issue:** 25 of 29 phone-number boxes do not offer the visitor's saved number, and no form sets the keyboard's action key
- **2. Affected page or component:** 19 /apply-visa forms, /contact, /flights, /hotels, /group-tickets, /transport, /visas/saudi-arabia-umrah, /track
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Read from the HTML and from /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/widths.json ('controls' list). What is right: every phone box is type=tel (number pad), every email box type=email, every date a native date picker. What is missing: of 29 phone boxes only 4 (the three booking forms and the trip planner) carry autocomplete="tel"; the email box on the 19 visa forms has no autocomplete; the name box on /contact has none; 23 of 26 number boxes (travellers, passengers, nights) have no inputmode, so iPhones show the full keyboard with a number row instead of the digit pad; no field anywhere sets enterkeyhint, so the keyboard's action key never says 'Next' or 'Send'; the booking-reference box on /track does not switch on capitals although references are written in capitals (MF-REQ-…). The booking form asks for files with a list of file endings while the visa forms use 'image/*': whether both offer 'Take photo' on customers' phones was not tested (no real phone available).
  - `site:apply-visa/uae/index.html:166` — "<input type="tel" id="avWa" placeholder="+92 3XX XXXXXXX" style="
  - `site:book/umrah-economy-15/index.html:163` — "<input type="tel" id="bkWa" placeholder="03xx xxxxxxx or +92 3xx xxxxxxx" autocomplete="tel">"
- **5. Current condition:** Nothing is broken. On 25 forms the visitor types an 11-digit number by hand where the phone could have offered it in one tap.
- **6. Why it is a problem:** The WhatsApp number is the one field every form needs. Each digit typed on a phone is a chance to mistype or give up; a wrong digit means the team cannot reply.
- **7. Recommended solution:** Copy the pattern the booking form already uses: autocomplete="tel" on every phone box, autocomplete="email" and "name" where they apply, inputmode="numeric" on the count boxes, enterkeyhint="next" on all but the last field and "send" on the last, autocapitalize="characters" on the tracking box, and accept="image/*,application/pdf" on every upload. No visible change.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** Faster, more accurate phone numbers on every enquiry form.
- **10. Expected technical or SEO benefit:** Consistent field attributes across all forms; invisible to the eye.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Nothing is broken; an invisible convenience.
- **Source:** A16-13

### M-115 — The empty Reviews and News pages are public and open to Google; hide them until there is real content

- **1. Issue:** The empty Reviews and News pages are public and open to Google; hide them until there is real content
- **2. Affected page or component:** /reviews, /news and the 'Reviews' box at the foot of /faqs
- **3. Responsible specialist:** UI/UX (Agent 03); Technical SEO (Agent 07)
- **4. Actual evidence:** Page text read in the checkout and in scratchpad/shots/reviews--mobile-s02.jpg and news--mobile-s02.jpg: /reviews shows 'No reviews published yet.'; /news shows no posts; the FAQ page ends with a 'Reviews' box saying reviews 'will appear here once published'. /reviews is in the sitemap (evidence/INVENTORY.md). The empty states themselves are tidy and honest.
  - `site:reviews/index.html:137` — "<h3>No reviews published yet.</h3>"
  - `site:faqs/index.html:170` — "Reviews shared by our pilgrims and travellers will appear here once published."
- **5. Current condition:** A visitor looking for proof that others have travelled with you finds a page that says there is none.
- **6. Why it is a problem:** An empty reviews page is worse than no reviews page: it turns 'not shown' into 'none'.
- **7. Recommended solution:** Take /reviews and /news out of the site (and the Reviews box off the FAQ page) until you have real, permitted customer reviews and real announcements. Never fill them with invented content. When you do have reviews, show three on the home page and link to the full page.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** No page that advertises an absence of customers.
- **10. Expected technical or SEO benefit:** Two fewer thin pages.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged. Batch 1 already takes /reviews out of the sitemap; hiding or keeping the two pages is the owner's choice. Never fill them with invented content; the route to real reviews is M-014.
- **Merged from:** A03-24 (UI/UX): Reviews and News pages are public but empty ('No reviews published yet'); hide them until there is real content; A07-16 (Technical SEO): Two empty placeholder pages are open to Google: /reviews (in the sitemap) and /news

### M-116 — No email address or social links are shown on the site, although the contact description promises Facebook, Instagram and TikTok

- **1. Issue:** No email address or social links are shown on the site, although the contact description promises Facebook, Instagram and TikTok
- **2. Affected page or component:** /contact description; footer and contact block on every page
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13); Branding & Corporate Identity (Agent 02)
- **4. Actual evidence:** contact/index.html line 21, the description shown in Google results: '… Lahore office, inquiry form, Facebook, Instagram and TikTok. Pakistan-wide.' grep for links to facebook, instagram, tiktok, youtube or linkedin in all 174 HTML files: 0 visible links; the three profile addresses exist only inside the hidden structured data (167 pages). grep for mailto: or a company email address: none — the only email-like strings are form placeholders. The rendered check on the local copy (scratch script dom_check.cjs) confirms 0 social links and 0 email links on /contact.
  - `site:contact/index.html:21` — "Lahore office, inquiry form, Facebook, Instagram and TikTok. Pakistan-wide."
  - `site:contact/index.html:63` — ""https://www.facebook.com/profile.php?id=61570379166128","
- **5. Current condition:** Someone who clicks through from Google expecting the Facebook or Instagram page finds no link to it. There is no email address for customers who prefer one, or for the directories and forms that require one.
- **6. Why it is a problem:** Active social pages are part of how people check that a travel agent is real. Linking to them visibly, and using the same links on the Google profile, also helps Google connect those pages to the business. The description should not promise what the page does not have.
- **7. Recommended solution:** Add small Facebook, Instagram and TikTok links to the footer and the contact page (the owner approves the look), using the same addresses as the structured data; if the Facebook page has a username, use that address instead of the long numeric one. Add a business email address if the owner has one. Otherwise change the description to match the page.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Visitors can check the business's social pages in one tap.
- **10. Expected technical or SEO benefit:** Visible links that match the sameAs list strengthen the tie between the site and its profiles.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged with the brand report that documents use two email addresses and the social profiles have three different names. The single phone number is consistent everywhere and should stay so.
- **Merged from:** A13-13 (Local SEO & Google Business): The contact description promises Facebook, Instagram and TikTok, but the site shows no social links and no email address; A02-07 (Branding & Corporate Identity): Contact identity is split: no email on the site, a Gmail and a domain address on documents, three differently named social profiles

### M-117 — The address is written six ways; the footer on 168 pages uses a shortened form

- **1. Issue:** The address is written six ways; the footer on 168 pages uses a shortened form
- **2. Affected page or component:** Footer on 168 pages; address rows on /contact, the home page and /about; cash-payment notes on 24 pages
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** Counts from the site's HTML files: the structured data uses '…51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1' (169 times, 167 pages). The footer and the contact rows use '…Shaukat Ali Rd, Township Block 1 Sector B1, Lahore 54770' (179 times, 168 pages). Four more forms appear: 'Township (Block 1, Sector B1)', 'Township Block 1, Sector B1', a three-line block on the Lahore page, and the short '3rd Floor, City Star Centre, Township, Lahore' (43 times, 24 pages). The project's own rule: any variation, 'abbreviating "Road" to "Rd"' included, 'splits your citation signal' (docs/BACKLINKS.md line 22), and '"Rd" here against "Road" there weakens the match' (lib/core/constants/app_constants.dart line 52). The phone number has no such problem: one number, 502 visible uses, always '+92 325 7359610'.
  - `site:contact/index.html:188` — "3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Rd, Township Block 1 Sector B1, Lahore 54770</p>"
  - `site:contact/index.html:56` — ""streetAddress": "3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1","
- **5. Current condition:** It is the same address every time, but the punctuation and 'Rd' or 'Road' differ between what visitors read and what Google is told.
- **6. Why it is a problem:** The effect is small — Google understands 'Rd' — but the fix is a copy-and-paste, and the address on the site should be the exact string the owner pastes into Google, Bing, Apple and every directory.
- **7. Recommended solution:** Use one string wherever a full address is shown: '3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770, Pakistan' — after the owner confirms the building name and the road against the Google Maps pin (A13-15). The short form is fine inside running text such as payment notes.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** One address to copy and paste for every listing, with no room for typing slips.
- **10. Expected technical or SEO benefit:** The visible address matches the structured data and the listings character for character.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The same address every time, differently punctuated. Settle after M-055.
- **Source:** A13-08

### M-119 — The six old-address redirects pass through an insecure http:// address first, and with a trailing slash they drop campaign tags

- **1. Issue:** The six old-address redirects pass through an insecure http:// address first, and with a trailing slash they drop campaign tags
- **2. Affected page or component:** nginx.conf; /umrah, /mavensfly, /4-countries-tour, /about-mavensfly, /baku-tour-azerbaijan-travel, /visa-assistancewith-mavensfly
- **3. Responsible specialist:** Technical SEO (Agent 07); Pre-rendering, SSR & Frontend Performance (Agent 06); Technical Architecture & System (Agent 05); Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** evidence/LIVE.md lines 17, 20, 41, 103, 144, 168: each of the six returns 301 with Location http://mavensflytravel.com/... (http, not https). My own check on 2 December 2026: curl -L https://mavensflytravel.com/umrah?x=1 took 2 redirects (301 to http://mavensflytravel.com/umrah-packages?x=1, then 301 to https://mavensflytravel.com/umrah-packages?x=1, then 200); curl -L http://www.mavensflytravel.com/umrah took 4 redirects. Cause: nginx.conf lines 57-62 use 'rewrite ... permanent' with a path only, so nginx builds the full address itself using the scheme it sees, which is http because encryption ends at Cloudflare. The local copy shows the same: Location http://127.0.0.1:8188/umrah-packages?x=1. Also, with a trailing slash the rule does not match: https://mavensflytravel.com/umrah/ returned 200 with the 449-byte 'Redirecting…' stub page, which combines a noindex tag with a canonical tag pointing elsewhere (umrah/index.html lines 6-8), two signals that contradict each other. Related: A05-16 (the redirects are defined three times) and A18-17 (campaign tags are lost on the trailing-slash form); this entry adds the measured chain lengths and a tested one-hop rule.
  - `site:nginx.conf:61` — "rewrite ^/umrah$ /umrah-packages permanent;"
  - `evidence:LIVE.md:144` — "| `/umrah` | 301 | http://mavensflytravel.com/umrah-packages |"
- **5. Current condition:** Someone following an old link such as mavensflytravel.com/umrah is sent first to an unencrypted http address and then back to https before the page loads. From an old http://www link it takes four redirects.
- **6. Why it is a problem:** Each extra hop slows the visit and is a point where a crawler can give up; the unencrypted hop is also a real plain-text request because the site sends no HSTS header. Old addresses are exactly the ones other websites and old posts still link to, so they should hand over to the new page in one clean step.
- **7. Recommended solution:** Replace the six rewrite lines with a lookup that returns the full https address in one step and also accepts a trailing slash (tested on a private copy; all six returned a single 301 to https with the query string kept): above the server blocks add 'map $uri $mf_legacy_target { default ""; ~^/umrah/?$ /umrah-packages; ~^/mavensfly/?$ /tours; ~^/4-countries-tour/?$ /package/4-countries-tour; ~^/about-mavensfly/?$ /about; ~^/baku-tour-azerbaijan-travel/?$ /package/baku-tour; ~^/visa-assistancewith-mavensfly/?$ /visas; }' and inside the main server block 'if ($mf_legacy_target) { return 301 https://mavensflytravel.com$mf_legacy_target$is_args$args; }'. (An equally valid smaller change is 'absolute_redirect off;', which makes nginx send a path-only Location.) Once the server always answers these addresses, delete the six stub folders, or at least remove the noindex tag from them. Note: the same server block also answers for staging.mavensflytravel.com. If that host is brought back, use the path-only form instead ('absolute_redirect off;' plus 'return 301 $mf_legacy_target$is_args$args;') so a tester on staging is not sent to the live site; I ran that form too and it returned one 301 with a path-only Location and the query string kept.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Old links, bookmarks and shared posts open the right page faster and never touch an unencrypted address.
- **10. Expected technical or SEO benefit:** One-hop https redirects for all legacy URLs; removes the http downgrade and the contradictory stub pages.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 4 confirmed (of 4 specialist findings merged here)
- **Chief Auditor's ruling:** Four specialists met the same six redirects; rated Medium once and Low three times, ruled Low. The tested fix returns one https redirect, accepts a trailing slash and keeps the query string.
- **Merged from:** A07-04 (Technical SEO): The six old-address redirects point to an insecure http:// address first, adding an extra hop; A06-13 (Pre-rendering, SSR & Frontend Performance): The six old addresses redirect through plain http first, adding a second hop; A05-16 (Technical Architecture & System): Old-address redirects are defined three times and behave differently; one sends visitors to an http:// address; A18-17 (Analytics, Tracking & MarTech): Old short links with a trailing slash (for example /umrah/) drop campaign tags on the way to the new page

### M-120 — The Bing/Yandex fast-indexing key file (IndexNow) was not carried over to the new site

- **1. Issue:** The Bing/Yandex fast-indexing key file (IndexNow) was not carried over to the new site
- **2. Affected page or component:** Site root of mavensflytravel.com; the old tool tool/seo/indexnow.mjs
- **3. Responsible specialist:** Technical SEO (Agent 07)
- **4. Actual evidence:** The old project notified Bing and Yandex of new and changed pages through IndexNow and proved ownership with a key file served from the site root (tool/seo/indexnow.mjs lines 9-11; the file is in web/ of this repository). The site repository has no such file (0 matching files in its root), and my request for that file name on https://mavensflytravel.com on 2 December 2026 returned 404. The static site also has no step that sends the notification. The owner notes still describe IndexNow as live (docs/OWNER-TODO.md line 3). Related: A05-12 notes that the console's build still runs the old IndexNow step for the public domain.
  - `console:tool/seo/indexnow.mjs:9` — "// Verification: the key below is also served as a static file at"
  - `console:docs/OWNER-TODO.md:3` — "sitemap, GA4 code and IndexNow are all live"
- **5. Current condition:** A feature the owner was told is live stopped working at the move: the key file that proves ownership returns 404, and the only thing still sending notifications is the staff console's build (Dockerfile line 138 in this repository), which submits the old storefront's list of 145 addresses for the public domain, including 7 /book/<tour> addresses that no longer exist.
- **6. Why it is a problem:** Bing feeds Copilot, DuckDuckGo and other assistants. IndexNow is the quick way to tell it about a price change or a new page; without it Bing waits for its own schedule. Google does not use IndexNow, so this affects Bing-family search only.
- **7. Recommended solution:** Copy the key file from web/ in this repository to the root of the site repository (it is a public file by design). Remove the 'node tool/seo/indexnow.mjs' line from the staff console's Dockerfile, so the console build stops submitting a stale list for a site it no longer publishes. Add a small step to the site's own publish routine that posts the list of changed addresses to api.indexnow.org, reusing the logic of tool/seo/indexnow.mjs with the sitemap generator's URL list (A07-06).
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** New packages and price changes reach Bing and Copilot within hours.
- **10. Expected technical or SEO benefit:** Restores a working IndexNow key location and submission path.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Fixed; live since 3 December 2026 (release 1, invisible fixes)
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The key file is restored on the fix branch. Sending the notification on each publish is not automated.
- **Source:** A07-19

### M-121 — FAQ data for search engines on 16 pages describes 44 questions that do not appear anywhere on the page

- **1. Issue:** FAQ data for search engines on 16 pages describes 44 questions that do not appear anywhere on the page
- **2. Affected page or component:** /umrah-packages (6 questions), /package/umrah-economy-15, /package/umrah-executive-10, /package/umrah-vip-7 (2 each), /visas/saudi-arabia-umrah (4), 11 guides (28 in total), plus 1 of 18 on /faqs; separately, one marked-up answer differs from the visible answer on 16 further pages (/faqs, /package/dubai-tour, /package/malaysia-tour, /ramadan-umrah-packages-2027, /tours and 11 /visas/<country> pages)
- **3. Responsible specialist:** Technical SEO (Agent 07)
- **4. Actual evidence:** 83 pages carry an FAQPage block with 300 questions in total. Compared with each page's own text (HTML and rendered, including collapsed parts): 249 questions appear word for word, 6 reworded, 45 not at all. On 16 pages none of the marked-up questions is on the page (44 questions); the 45th is on /faqs. Where the question is visible, the marked-up answer differs from the visible answer on 16 pages (16 answers), for example the document list on /visas/uae. (The earlier figure of 32 pages and 53 answers counted the 16 pages with missing questions twice.) Google's structured data guidelines say 'Don't mark up content that is not visible to readers of the page'. Google's Search Central update log records that the FAQ rich result stopped appearing from 7 May 2026 and its documentation was removed on 15 June 2026, so this markup earns nothing in Google today.
  - `site:umrah-packages/index.html:89` — "{"@context":"https://schema.org","@type":"FAQPage","mainEntity":[{"@type":"Question","name":"What is the cheapest Umrah package from Pakistan?""
- **5. Current condition:** Sixteen pages tell search engines 'this page answers these questions' while the visitor sees no such questions or answers.
- **6. Why it is a problem:** Markup that does not match the visible page breaks Google's structured-data rules; the penalty is losing rich results for the page, and four of these pages also carry the price markup worth protecting. The questions themselves are good content that visitors and AI answer engines would benefit from seeing.
- **7. Recommended solution:** Preferred: show the questions and answers on those 16 pages as a normal 'Questions, answered' section, using the exact wording in the markup (the three package pages and /umrah-packages gain useful content). Otherwise delete the FAQPage block from those pages. On the 16 other pages where one answer differs, make the markup and the visible answer the same text. Keep the FAQ blocks that already match.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Visitors on the main package pages see answers to common questions; the site's price markup is not put at risk by a rule breach.
- **10. Expected technical or SEO benefit:** Structured data becomes a true description of each page.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Preferred remedy: show the questions on the page, which also answers part of M-019.
- **Source:** A07-10

### M-122 — Every page also answers at three extra addresses (trailing slash, /index.html, double slash) instead of redirecting to the clean one

- **1. Issue:** Every page also answers at three extra addresses (trailing slash, /index.html, double slash) instead of redirecting to the clean one
- **2. Affected page or component:** All 167 real pages; nginx.conf
- **3. Responsible specialist:** Technical SEO (Agent 07)
- **4. Actual evidence:** evidence/LIVE.md lines 206-250: for all 8 pages tested, the address with a trailing slash, with /index.html and with a query string returns 200 with the same bytes as the clean address (for example /umrah-packages, /umrah-packages/ and /umrah-packages/index.html, 27,294 bytes each); //umrah-packages returns 200 too. Each copy carries the canonical tag of the clean address, and no internal link or sitemap entry uses these forms, so today this is tidy-up rather than damage. Upper-case addresses return 404 (/Umrah-Packages), which is acceptable.
  - `evidence:LIVE.md:207` — "| `/umrah-packages` | `/` | 200 |  | 27294 |"
  - `evidence:LIVE.md:208` — "| `/umrah-packages` | `/index.html` | 200 |  | 27294 |"
- **5. Current condition:** Each page can be opened at four or more addresses. The canonical tag tells search engines which one counts.
- **6. Why it is a problem:** The canonical tag is only a hint. A redirect is an instruction, and it also stops other sites and analytics from recording the same page under several names.
- **7. Recommended solution:** Add to the main server block in nginx.conf (tested on a private copy: each variant gave one 301 to the clean https address, real pages and the health check stayed 200): if ($request_uri ~ "^/index\.html(\?.*)?$") { return 301 https://mavensflytravel.com/$1; } if ($request_uri ~ "^(/[^?]+)/index\.html(\?.*)?$") { return 301 https://mavensflytravel.com$1$2; } if ($request_uri ~ "^(/(?!admin/)[^?]*[^/?])/+(\?.*)?$") { return 301 https://mavensflytravel.com$1$2; } if ($request_uri ~ "^[^?]*//") { return 301 https://mavensflytravel.com$uri$is_args$args; } They test $request_uri, the address the visitor typed, so nginx's own internal lookups of index.html cannot trigger a loop. Leave query strings alone; the canonical tag already handles them and tracking links need them.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** One address per page everywhere: in Google, in analytics and in links people share.
- **10. Expected technical or SEO benefit:** Duplicate URL variants are consolidated by 301 rather than by hint.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Not a fault: each page's canonical tag already tells search engines which address counts. Optional tidy-up; no need to do it now.
- **Source:** A07-15

### M-123 — Head-tag tidy-up: one identical keywords line on all 167 pages, a 32-pixel favicon, one share image for every page

- **1. Issue:** Head-tag tidy-up: one identical keywords line on all 167 pages, a 32-pixel favicon, one share image for every page
- **2. Affected page or component:** The <head> of all 167 real pages; favicon.png and favicon.ico
- **3. Responsible specialist:** Technical SEO (Agent 07)
- **4. Actual evidence:** inventory.json, 167 real pages: the meta keywords tag is the same string on every page, including the privacy policy and the Dubai visa page; og:image is /og-image.png on all 167; og:type is 'website' on all 167, including the 26 guides; no page sets og:locale or a max-image-preview robots value. favicon.png is 32 x 32 pixels and favicon.ico is the same PNG bytes under another name (file and cmp output); Google's favicon guide (read 2 December 2026) accepts it but recommends 'a favicon that's larger than 48x48px'. Descriptions: 22 are under 110 characters and 5 under 70 (INVENTORY.md 'Description shorter than 70 characters'). Title endings: 'MavensFly' on 104 pages, 'MavensFLY' on 28, 'MavensFly Travel' on 12, 'MavensFly Travel & Tours' on 5; 18 titles do not end with the brand (15 have no brand at all; the home, /contact and /about titles carry it earlier). Already correct and to be kept: lang='en' and the same viewport on all 167, no hreflang needed for a single-language site. Related: A08-13 covers the wording of titles and descriptions.
  - `site:info/privacy-policy/index.html:22` — "<meta name="keywords" content="Umrah packages, Umrah visa, Baku tour, visa assistance, travel agency Pakistan, MavensFly">"
- **5. Current condition:** Nothing here is broken. These are small inconsistencies left from building 167 pages from one template.
- **6. Why it is a problem:** Search engines ignore the keywords tag, so an identical one on every page is only clutter; a larger favicon and page-specific share images make the brand look sharper in search results and in WhatsApp; one spelling of the brand in every title helps it be recognised as one name.
- **7. Recommended solution:** Remove the meta keywords tag everywhere. Add <link rel="icon" type="image/png" sizes="192x192" href="/icons/Icon-192.png"> (the file already exists) and make favicon.ico a real 48 x 48 icon. Add <meta name="robots" content="max-image-preview:large"> to indexable pages. Give the main templates their own share image (Umrah, visas, tours) and set og:type 'article' on guides. Lengthen the 22 short descriptions and choose one brand spelling for title endings (Agents 02 and 08 own the wording).
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** A more consistent, polished appearance in search results and share previews.
- **10. Expected technical or SEO benefit:** Cleaner head section; favicon meets Google's recommended size; larger image previews allowed.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The specialist says nothing here is broken. Do it only alongside other work on the page heads.
- **Source:** A07-20

### M-124 — Hidden data for search engines: only price, breadcrumb and business data can still earn a display; 84 FAQ and HowTo blocks earn nothing

- **1. Issue:** Hidden data for search engines: only price, breadcrumb and business data can still earn a display; 84 FAQ and HowTo blocks earn nothing
- **2. Affected page or component:** Product data on 22 pages, BreadcrumbList on 137, TravelAgency on 167, Article on 26, FAQPage on 83, HowTo on 1
- **3. Responsible specialist:** Technical SEO (Agent 07); Google Search & Indexing (Agent 12); Answer Engine Optimization (Agent 09); AIO & AI Search Readiness (Agent 11)
- **4. Actual evidence:** Google's structured data gallery, read 3 December 2026 (developers.google.com/search/docs/appearance/structured-data/search-gallery), lists 25 features. FAQ, HowTo and the sitelinks search box are not among them; Article, Breadcrumb, Local business, Organization, Product, Review snippet and Vacation rental are. Set against evidence/inventory.json: (a) Product, 22 pages. Google's product-snippet page (read the same day) requires a name plus one of review, aggregateRating or offers, and supports 'pages that focus on a single product'. The 10 /package/<name> pages meet this and the price in the data equals the price on the page on all 10 (my check against main_text.json). The other 12 pages are lists, guides or offers that repeat a package's block, in each case with the address of a different page as its identity (for example umrah-packages/10-days-umrah/index.html line 86 declares the product of /package/umrah-executive-10); Google 'recommend[s] focusing on adding markup to product pages instead of pages that list products'. No Product block has priceValidUntil (A07-21). (b) Breadcrumb, 137 pages, required fields present; Google states the feature 'is available on desktop'. 30 pages have none: the home page (correct), the 19 apply-visa forms, /account and the 9 /services pages. (c) Local business: the TravelAgency block on 167 pages has the two required fields, name and address; logo address answers 404 (A07-09, fixed in batch 1); hours and map point missing (A13-06). (d) Article on 26 guides: no image (A07-21). (e) FAQPage on 83 pages and HowTo on 1: no Google display any more (A07-10 gives the retirement dates). (f) Review stars: 0 pages carry rating data, which is correct (see A12-07). TouristTrip (7 pages), TouristDestination (20) and Service (20) are valid schema.org types with no Google rich result. Correction from the independent re-check: Replace 'The other 12 pages are lists, guides or offers that repeat a package's block, in each case with the address of a different page as its identity' with: 10 of the other 12 pages repeat a package's block under the identity of a /package page (/umrah-packages, /umrah-cost-from-pakistan and eight /umrah-packages/<length> pages). The remaining two, /ramadan-offer and /ramadan-umrah-packages-2027, carry their own Product with their own offer (PKR 550,000; PKR 450,000 to 1,200,000) and no borrowed identity.
  - `site:package/umrah-economy-15/index.html:86` — ""@type":"Product","@id":"https://mavensflytravel.com/package/umrah-economy-15""
  - `site:umrah-packages/10-days-umrah/index.html:86` — ""@type":"Product","@id":"https://mavensflytravel.com/package/umrah-executive-10","name":"Executive Umrah Package""
- **5. Current condition:** The site carries nine kinds of hidden data for search engines. Three can still change how a result looks in Google: a price under the 10 package pages, a breadcrumb trail in place of the raw address on desktop, and business facts for the company panel. The rest is harmless but earns no display.
- **6. Why it is a problem:** Effort should go where a visible result is possible. A price line under a package result is the one extra this site can honestly show today. The same three products are also declared on 10 other pages; whether that weakens the price line is not known, but one product on one page is what Google's rule describes. Whether Google shows any rich result is Google's choice and cannot be promised.
- **7. Recommended solution:** 1) Keep Product data only on the 10 /package pages; remove the repeated blocks from the 12 other pages (A07-21 has the detail), and add an image and a priceValidUntil date the owner will honour. Google notes a snippet 'may not display if the priceValidUntil property indicates a past date', so the date must be kept current. 2) Publish batch 1 so the logo address works; add hours and the map point once the owner confirms them (A13-06). 3) Add an image to the 26 Article blocks. 4) Leave FAQ and HowTo blocks where the same text is visible on the page; delete those that describe text the page does not show (A07-10). Do not spend time adding more FAQ markup. 5) After publishing, open each template once in Google's Rich Results Test and check the Product snippets and Breadcrumbs reports in Search Console (A12-01 step 11). Correction from the independent re-check: Step 1 should read: keep Product data on the 10 /package pages and on /ramadan-offer, which is a single offer at one price that matches the page. Remove the repeated blocks from the 10 pages that borrow a /package identity (A07-21). For /ramadan-umrah-packages-2027, a page of three price bands, the owner decides: keep the range or remove it; if kept, the top figure must match the page, which says '1,200,000+'. Add an image and a price-validity date the owner will honour to the blocks that stay. Steps 2 to 5 stand.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** The package results can show their price in Google, which is what price-comparing Umrah shoppers look for; no effort wasted on markup Google has retired.
- **10. Expected technical or SEO benefit:** One product per page, valid against Google's current product-snippet rules; structured data that matches the page.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 2 not yet re-checked; 1 confirmed; 1 confirmed with corrections; 1 added by the skeptic (of 5 specialist findings merged here)
- **Chief Auditor's ruling:** Four reports on what the hidden data is worth, agreeing on the main point: Google stopped showing FAQ results in May 2026 and HowTo results in 2023, so no more of that markup is to be added and nobody should promise the owner 'rich results' from it. Accepted: keep product data on the 10 package pages only, add images, and state visa fees as data once there is one fee per visa (M-048) and one price source (M-034). A price validity date is a promise: add one only if the owner will honour it. Whether Google shows any of it is Google's choice. Added on re-check (A07-91): the breadcrumb data sent to search engines disagrees with the trail shown on the page on 90 of 137 pages, and on 23 the levels differ. The visible trail was made into links on the fix branch (A3); the hidden data was not touched. Decide one trail per page family and write both from it.
- **Merged from:** A07-21 (Technical SEO): Structured data is valid but minimal: guides lack an image and a visible date, prices lack a validity date, one product sits on 7 pages; A12-06 (Google Search & Indexing): Rich results: three kinds are within reach today (price line, breadcrumb trail, business facts); 84 FAQ and HowTo blocks earn nothing; A09-09 (Answer Engine Optimization): FAQ and HowTo data can no longer earn a special display in Google: put effort into the visible answers, not more markup; A11-05 (AIO & AI Search Readiness): Only package prices exist as data; visa fees, processing times and trip lengths are sentences a machine has to interpret; A07-91 (Technical SEO): Breadcrumb data sent to search engines disagrees with the trail shown on the page on 90 of 137 pages; on 23 the levels differ

### M-125 — Home page and Umrah packages page chase the same phrase; the home title does not say 'Lahore' or 'travel agency'

- **1. Issue:** Home page and Umrah packages page chase the same phrase; the home title does not say 'Lahore' or 'travel agency'
- **2. Affected page or component:** / and /umrah-packages
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08)
- **4. Actual evidence:** Both titles lead with "Umrah Packages … Pakistan" and the home description opens "Umrah packages from Pakistan". The word "Lahore" — the one place the business can prove it exists — is in the small line above the home heading but not in the home title or heading (the description mentions Lahore only as a departure city). The home description promises "7–21 days" although the three fixed packages are 15, 10 and 8 days. Search observation, 2 Dec 2026, made with a US-based web search tool — not Google Pakistan and not a rank tracker. For "MavensFly Travel and Tours Lahore" the site itself was not among the 19 results I saw; the first result was a job-listing page about the company (https://www.mustakbil.com/companies/company/138370). Related findings by colleagues: A13-16 recommends making /travel-agency-in-lahore the real local page; the home title proposed here supports it.
  - `site:index.html:20` — "<title>MavensFly — Umrah Packages, Tours &amp; Visas from Pakistan</title>"
  - `site:umrah-packages/index.html:20` — "<title>Umrah Packages 2026 Pakistan — from PKR 285,000 | MavensFly</title>"
- **5. Current condition:** The two most important pages aim at one phrase, and neither is aimed squarely at the brand-plus-city search that a customer who has heard of MavensFLY will type.
- **6. Why it is a problem:** The home page should win searches for the company name and "Umrah / travel agency Lahore"; the packages page should win "Umrah packages" searches. When both try for the same phrase, each is weaker.
- **7. Recommended solution:** Home title: "MavensFLY Travel & Tours, Lahore — Umrah, Visas & Tours". Home heading: "Umrah Packages, Visas & Tours from Lahore, Pakistan". Home description: "MavensFLY Travel & Tours, Township, Lahore: Umrah packages from PKR 285,000, Umrah and visit visas, tours and flights. WhatsApp +92 325 7359610." Let /umrah-packages carry the "Umrah packages 2027 Pakistan — prices" phrase (issue A08-05).
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** People who search the company name or "travel agency Lahore" get a listing that says who and where MavensFLY is.
- **10. Expected technical or SEO benefit:** Clear division of keywords between the home page (brand and local) and the packages page (product).
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from Medium and held: the home page title should not be changed on the strength of searches run from a US-based tool. Decide when Search Console data exists (M-020).
- **Source:** A08-15

### M-126 — No page is cached at Cloudflare: every page view makes a round trip to the origin server

- **1. Issue:** No page is cached at Cloudflare: every page view makes a round trip to the origin server
- **2. Affected page or component:** All 168 HTML pages (Cache-Control: no-cache, cf-cache-status: DYNAMIC)
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** LIVE.md routes table: all 167 pages that return 200 have Cache-Control no-cache and CF cache DYNAMIC. live.json: HTML first byte arrives 151-437 ms after the TLS handshake (median 175 ms) from the audit location in the United States, against 39-84 ms for files Cloudflare answers itself. The pages are identical for every visitor and set no cookie (home page response headers in LIVE.md), so they are safe to cache. Not measured: the same figures from Pakistan. They depend on where the Coolify server is, which is not recorded in either repository.
  - `evidence:LIVE.md:16` — "| `/` | 200 |  | br | 8043 | 31319 | 777 | no-cache | DYNAMIC | yes |"
  - `site:nginx.conf:46` — "# HTML (and sitemap/robots) is never cached."
- **5. Current condition:** Cloudflare passes every page request through to the nginx container and waits for it. This was chosen so that deploys show immediately.
- **6. Why it is a problem:** If the server is far from Pakistan, every page view by a Pakistani visitor pays that distance twice (there and back) before the first byte. It also means the site is down whenever the single container is down, although Cloudflare could keep serving pages.
- **7. Recommended solution:** In Cloudflare add one Cache Rule for mavensflytravel.com HTML: eligible for cache, edge TTL 1-4 hours, browser TTL "respect origin" (so browsers still re-check), and purge the cache after each deploy (one API call or the dashboard button). Optionally enable "Always Online"/serve-stale. First look at A06-15 to see how slow first byte really is for Pakistani visitors.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** Pages start loading sooner for visitors far from the server and stay available during a short server outage or redeploy.
- **10. Expected technical or SEO benefit:** HTML first byte served from the nearest Cloudflare location (about 40-80 ms in the US measurements instead of about 175 ms); origin load drops to near zero.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Cloudflare
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from Medium and not accepted for now: it adds a purge step to every publish, and today's set-up was chosen so changes show at once. Revisit if real-visitor data (M-095) shows a slow first response.
- **Source:** A06-09

### M-127 — CSS and JavaScript are compressed at the weakest setting (gzip level 1) and never with Brotli

- **1. Issue:** CSS and JavaScript are compressed at the weakest setting (gzip level 1) and never with Brotli
- **2. Affected page or component:** nginx.conf (gzip on, no gzip_comp_level); /assets/css/site.css and all /assets/js/*.js
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** LIVE.md: HTML is served with Brotli (Cloudflare re-compresses it) but site.css and every script arrive as gzip. The live sizes match gzip level 1, the nginx default: site.css 11,274 bytes on the wire against 11,037 for gzip -1 of the same file. Measured with node zlib on the repo files: site.css is 8,613 bytes at gzip level 6 and 7,538 with Brotli 11; the stylesheet plus the eleven home-page scripts are 54,400 bytes at level 1, 48,512 at level 6 and 41,298 with Brotli 11.
  - `site:nginx.conf:50` — "gzip on;"
  - `evidence:LIVE.md:336` — "| `/assets/css/site.css` | 200 | 41612 | 11274 | gzip | public, max-age=86400 | HIT |"
- **5. Current condition:** nginx compresses text files with its default, fastest and weakest level, and Cloudflare passes that through unchanged for CSS and JavaScript.
- **6. Why it is a problem:** The stylesheet blocks first paint; it is 22% bigger on the wire than it needs to be with one extra line of configuration. A small gain, but free.
- **7. Recommended solution:** Add `gzip_comp_level 6;` under `gzip on;` in nginx.conf. Better later: pre-compress with Brotli at build time, as the console repository already does for the Flutter app (docs/ARCHITECTURE.md, tool/build/precompress.mjs).
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Slightly faster first paint on slow connections at no cost.
- **10. Expected technical or SEO benefit:** About 6 KB less (11%) for CSS+JS on the home page with gzip 6, 13 KB less (24%) with Brotli.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** One line in the server file.
- **Source:** A06-12

### M-128 — Scripts load as 4 to 12 separate non-deferred files; Tag Manager (115 KB) is the largest script on every page

- **1. Issue:** Scripts load as 4 to 12 separate non-deferred files; Tag Manager (115 KB) is the largest script on every page
- **2. Affected page or component:** All 168 pages (scripts at end of <body>); 26 pages load 11-12 files including mf-staging-config.js
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** inventory.json: 878 external script tags, none with defer or async; 142 pages load 4 files (81 KB raw, about 30 KB compressed), 26 pages load 11-12 files. group-g.js (trip planner) and group-c.js (four service forms) are loaded on all 168 pages but used on 1 and 4. Coverage measured on the local copy (script coverage.cjs): 42-51% of first-party script and 27-44% of site.css is used at load, depending on the page. Lighthouse (live, phone, 28 runs): Google Tag Manager is 115 KB compressed, more than all first-party script together, and uses 108-208 ms of main-thread time on the slowed processor (blocking time median 62 ms, max 105 ms); 67% of it is unused at load. My before/after test: a private copy of the site with the fix applied (in the audit scratch folder, nothing published), served by the same nginx setup over HTTP/2, Lighthouse 12.8.2 phone preset with applied slow-4G throttling (1.47 Mbps, 562 ms added per request, processor slowed 4x), Tag Manager blocked, median of 3 runs. Lab numbers, not real visitors. Adding defer to the first-party scripts: LCP 3.8 to 3.3 s on / (11 scripts), no change on /umrah-packages.
  - `site:index.html:527` — "<script src="/assets/js/mf-staging-config.js"></script>"
  - `evidence:LIGHTHOUSE.md:82` — "Third parties: Google Tag Manager 115 KB, main thread 119 ms; Google Fonts 75 KB, main thread 6 ms; Cloudflare 10 KB, main thread 25 ms"
- **5. Current condition:** The scripts are small and sit at the end of the page, which is fine. They are, however, fetched at normal priority alongside the banner photo, and Tag Manager starts downloading from the first line of the page.
- **6. Why it is a problem:** This is not broken: blocking time is low on every tested page. It is listed because it is cheap to tidy and because Tag Manager is the single largest script a phone downloads.
- **7. Recommended solution:** Add `defer` to every first-party <script src> (order is preserved). Later merge them into one file per page type. Ask the analytics specialist whether Tag Manager can start after the page has painted; that trades a little bandwidth for possibly missing very short visits, so it is the owner's call.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** A little more bandwidth for the banner photo on the pages with the most scripts; cleaner pages to maintain.
- **10. Expected technical or SEO benefit:** Scripts move to low fetch priority and off the parser; fewer requests once bundled.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Adding 'defer' is accepted after testing the forms. Delaying Tag Manager is not accepted: it would undercount short visits just as counting starts (M-027).
- **Source:** A06-14

### M-129 — Phone held sideways: the open menu cannot be scrolled, and the header and bottom bar cover 39-48% of the screen

- **1. Issue:** Phone held sideways: the open menu cannot be scrolled, and the header and bottom bar cover 39-48% of the screen
- **2. Affected page or component:** Phone menu (burger button) on all 168 pages, landscape phones 568x320 to 844x390
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Local test, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/interact.cjs (interact.json): with the menu open I asked the browser which element sits at the centre of each of the 7 menu links. Portrait 320x568 to 430x932 and tablet 768x1024: all 7 reachable. Landscape: at 568x320 four links are unreachable (FAQ, Contact, Install the app, WhatsApp Enquiry); at 667x375, 740x360 and 800x360 two or three are (Contact at the page top, Install the app, WhatsApp Enquiry); at 844x390 two are. Scrolling the page does not help — I scrolled to 600 px and to 3,000 px and the same links stayed off-screen — because the menu is part of the header, the header is stuck to the top of the screen, and the open menu is 504 px tall on a screen 320-390 px high. Screenshots: /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/menu-open-667x375-scrolled.png, menu-open-568x320-top.png.
  - `site:assets/css/site.css:63` — ".mobile-nav{display:none;border-top:1px solid var(--line);background:#fff;padding:8px 24px 20px}"
  - `site:assets/css/site.css:54` — "header.site{position:sticky;top:0;z-index:100;"
- **5. Current condition:** In landscape the menu shows its first three to five links. The rest, including the only WhatsApp button in the menu, are cut off below the screen and no amount of scrolling brings them up.
- **6. Why it is a problem:** A visitor who rotates the phone (to read a price table or a photo, for example) loses the Contact and WhatsApp links in the menu. How many visitors use landscape is not known: no analytics is connected.
- **7. Recommended solution:** Give the open menu a maximum height of the screen minus the header (max-height: calc(100dvh - 77px)) and let it scroll (overflow-y: auto; overscroll-behavior: contain). Nothing changes in portrait, where all seven links already fit.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** The menu works whichever way the phone is held.
- **10. Expected technical or SEO benefit:** Removes a dead end in the shared header; two CSS declarations.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Partly fixed, live since 3 December 2026 (release 2): the open phone menu scrolls inside itself, so every link can be reached on a sideways phone; the header and bottom bar still take much of a sideways screen
- **Independent re-check:** 2 not yet re-checked (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two landscape defects fixed by one small set of rules. Downgraded from Medium: few visitors read or fill a form with the phone sideways.
- **Merged from:** A16-02 (Mobile & Responsive): Phone held sideways: the open menu cannot be scrolled, so Contact, 'Install the app' and 'WhatsApp Enquiry' can never be reached; A16-03 (Mobile & Responsive): Phone held sideways: the header and bottom bar cover 39-48% of the screen and the page headline is off the first screen

### M-130 — 15 destination pages squeeze 'Nearby destinations' into two columns on phones: place names are cut off

- **1. Issue:** 15 destination pages squeeze 'Nearby destinations' into two columns on phones: place names are cut off
- **2. Affected page or component:** /destinations/ istanbul, baku, makkah, madinah, jeddah, taif, paris, london, switzerland, maldives, abu-dhabi, bangkok, langkawi, kuala-lumpur, singapore
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Source: 15 destination pages carry an inline two-column rule on the card grid, which beats the stylesheet's one-column phone rule (the stylesheet's own comment at line 441 records the same trap for two other grids). Local measurement, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/widths.json: at 360 px each card is about 150 px wide with 98 px left for text; the headings 'Cappadocia' (109 px), 'Switzerland' (110), 'Makkah Al-Mukarramah' (119) and 'Madinah Al-Munawwarah' (126) are wider than their box on 7 pages. At 320 px the text box is 78 px and the card itself clips its content on the same 7 pages. At 390 and 412 px the columns remain two; at 412 px four headings are still wider than their box. Screenshots: /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/dest-istanbul-360-related.png, dest-istanbul-320-related.png, dest-jeddah-412-related.png.
  - `site:destinations/istanbul/index.html:177` — "<div class="list-grid" style="grid-template-columns:repeat(2,1fr)">"
  - `site:assets/css/site.css:441` — "inline grid-template-columns beats the 640px rules"
- **5. Current condition:** Every other card list on the site becomes one column on a phone. These 15 pages keep two narrow columns: 'Cappadocia' touches the card edge, the caption runs one or two words per line, and the button text wraps onto three lines.
- **6. Why it is a problem:** It looks broken on the pages meant to sell tours, and the two cards are the only onward links to the next destination.
- **7. Recommended solution:** Remove the inline style from the 15 pages and add a class (for example 'list-grid two') that is two columns from 641 px up and one column below. One search-and-replace plus one CSS line.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Destination pages look finished on a phone; onward links are easy to read and tap.
- **10. Expected technical or SEO benefit:** Removes an inline override; the layout obeys the shared breakpoints again.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from Medium: destination pages are not on a booking path. One search-and-replace.
- **Source:** A16-05

### M-131 — About 310 buttons, including 'Check options', 'Continue' and 'Submit', show in the phone's default font, not the site font

- **1. Issue:** About 310 buttons, including 'Check options', 'Continue' and 'Submit', show in the phone's default font, not the site font
- **2. Affected page or component:** 'Check options →' on all 168 pages; Continue, Back and Submit in the booking and visa forms (22 pages); quote buttons on flights, hotels, transport, group tickets, track, plan, account
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Local check, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/extra.cjs (extra.json): the browser reports the font of a button written as <button class="btn"> as 'Arial' (the browser default; on a real phone this is the phone's own system font), while a link written as <a class="btn"> and all body text report 'Nunito'. The .btn rule sets size and weight but no font family, and buttons do not inherit the page font unless told to. Counted in the HTML: 168 'Check options →', 50 'Continue →', 50 '← Back', 19 'Submit Application →', 3 'Submit booking →' and about 20 others. Visible in /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/enquiry-sheet-result-360x700.png: 'Check options →' is in a different typeface from everything around it.
  - `site:assets/css/site.css:40` — ".btn{display:inline-flex;align-items:center;justify-content:center;gap:8px;min-height:48px;padding:0 26px;border-radius:10px;font-size:16px;font-weight:700;text-decoration:none;border:2px solid transparent;cursor:pointer"
  - `site:index.html:502` — "<button class="btn btn-primary" type="submit">Check options →</button>"
- **5. Current condition:** Two buttons side by side can be in two typefaces: 'WhatsApp Enquiry' (a link) in Nunito, 'Check options' (a button) in the system font.
- **6. Why it is a problem:** Small, but it is on the buttons that matter most — the ones that move a booking forward — and it makes the forms look less finished than the rest of the site.
- **7. Recommended solution:** Add 'font-family: inherit' to the .btn rule. One line; every button then matches the site.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Forms and buttons look as polished as the rest of the page.
- **10. Expected technical or SEO benefit:** One typeface for all controls; no dependence on each phone's default font.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 4 December 2026 (release 4, design round 2 C6: every button, text box, drop-down and text area uses the site typeface)
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** One line in the stylesheet.
- **Source:** A16-10

### M-132 — Smallest phones (320 px): the News headline is cut off at the edge and inner-page headlines run to four or five lines

- **1. Issue:** Smallest phones (320 px): the News headline is cut off at the edge and inner-page headlines run to four or five lines
- **2. Affected page or component:** /news at 320 px; inner-page headlines on 25 pages at 320 px
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Local measurement at 320x568, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/widths.json: on /news the headline 'News & Announcements.' needs 319 px in a 280 px box and the photo block clips it, so the last letter and full stop are cut (screenshot /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/news-320-fold.png). Inner-page headlines are 36 px at 320 px — larger than the home page's 34 px — because their rule has a 36 px floor; at that size 19 pages wrap to four lines and 6 to five lines, and on 4 guide pages the headline is not fully on the first screen. No page scrolls sideways at 320 px as loaded (0 of 168). How many customers use a 320 px phone is not known; none appears among the six most common screens StatCounter lists for Pakistan (read 2 Dec 2026).
  - `site:assets/css/site.css:278` — ".page-hero h1{font-size:clamp(2.25rem,5vw,3.5rem)}"
  - `site:news/index.html:131` — "<h1 style="margin-top:14px">News &amp; Announcements.</h1>"
- **5. Current condition:** At 320 px one headline is visibly cut and long headlines fill most of the first screen.
- **6. Why it is a problem:** Low impact: few phones are this narrow. Worth one line of CSS because the same rule also tidies 360 px phones, where 13 pages wrap to four lines.
- **7. Recommended solution:** Lower the floor of inner-page headlines to 30 px below 400 px wide (clamp(1.875rem, 8vw, 3.5rem)) and add 'overflow-wrap: anywhere' to headings so a long word can never be clipped.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** No cut-off headline on any phone; more of the page visible on the first screen.
- **10. Expected technical or SEO benefit:** Headline size scales smoothly from 320 px up instead of stopping at 36 px.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Single measured report; affects only the narrowest phones.
- **Source:** A16-11

### M-133 — iPhones with a notch: only the bottom bar keeps clear of the hardware; the top bar and sides do not

- **1. Issue:** iPhones with a notch: only the bottom bar keeps clear of the hardware; the top bar and sides do not
- **2. Affected page or component:** Top bar, header and page content on all pages: iPhone in landscape, and iPhone when opened from the home-screen icon
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Source: every page asks for the whole screen (viewport-fit=cover) and, for the home-screen version, a see-through status bar (black-translucent). The stylesheet pads for the bottom safe area in four places (bottom bar, panels, price bar, page bottom) and nowhere for the top, left or right. Emulation on the local copy, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/safearea.cjs (Chromium's safe-area override): with a 47 px top inset the top-bar phone number sits at y = 6-35, entirely inside the status-bar zone; with 47 px side insets in landscape the phone number, logo and headline start at x = 24, inside the notch zone. The bottom bar behaves correctly (it grows from 69 to 103 px). This is an emulation: it was NOT checked on a real iPhone, so it is reported as a recommendation.
  - `site:index.html:5` — "<meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover">"
  - `site:index.html:10` — "<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">"
- **5. Current condition:** Expected on a notched iPhone: opened from the home-screen icon, the clock and battery sit on top of the phone number and 'Government Registered'; in landscape the left edge of the text runs under the notch.
- **6. Why it is a problem:** It only affects iPhones (about one phone visitor in ten in Pakistan by StatCounter, November 2026) and only in these two situations, but it is exactly what a customer who followed 'Get the app' would see first.
- **7. Recommended solution:** Add top padding of env(safe-area-inset-top) to the top bar, and left/right padding of max(24px, env(safe-area-inset-left/right)) to the page container, top bar and bottom bar. On Android and on desktop these values are zero, so nothing changes there. Check on one notched iPhone before and after.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** The home-screen version looks right on iPhones.
- **10. Expected technical or SEO benefit:** Completes the safe-area handling the bottom bar already has.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Expected from the code, not seen on a device; include in the real-phone check (M-083).
- **Source:** A16-12

### M-134 — Tablets (768 px) get a working two-column layout with the phone menu and bottom bar; optional polish only

- **1. Issue:** Tablets (768 px) get a working two-column layout with the phone menu and bottom bar; optional polish only
- **2. Affected page or component:** All pages between 641 and 900 px wide (tablets held upright); guide and article pages at 768 px
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Local check at 768x1024, /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/extra.cjs and snap.cjs: package, service, tool, trust, visa and tour grids are two columns; package pages show the facts and both buttons side by side (/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/package-768-fold.png, visas-768-grid.png). So it is a designed in-between layout, not a stretched phone page. Three things remain phone-like: (1) the burger menu and the five-item bottom bar stay until 900 px, although a 768 px screen has room for the seven menu links in a row (at 912 px the full menu fits with space to spare: it ends at x = 888); (2) guide paragraphs are 662 px wide at 15.5 px text, about 85 characters a line, where 60-75 is the comfortable range; (3) on the booking form the package photo is about 656x330 px (read from the screenshot), so the first field sits almost a full screen below the step heading (/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/book-768-form.png). No page overflows at 768, 820 or 1024 px (0 of 168).
  - `site:assets/css/site.css:224` — "nav.main,.header-cta{display:none}"
  - `site:assets/css/site.css:417` — ".list-grid{grid-template-columns:repeat(2,1fr)}"
- **5. Current condition:** Tablets get a tidy two-column page with phone navigation. It works; it is not broken.
- **6. Why it is a problem:** Tablet share of visits is not known (no analytics). This is polish, listed so the owner knows the tablet view was checked and is sound.
- **7. Recommended solution:** Keep the layout. Optional polish: cap reading text at about 68 characters (max-width: 68ch on guide paragraphs); on the booking form show the package photo as a small thumbnail beside the title from 641 px up. Leave the bottom bar as it is unless analytics later shows meaningful tablet traffic.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** Guides are easier to read on tablets; the booking form starts sooner.
- **10. Expected technical or SEO benefit:** Two small CSS additions; no breakpoint changes.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The specialist's own verdict is 'it works; it is not broken' and 'keep the layout'. Recorded for completeness; no change is recommended.
- **Source:** A16-14

### M-135 — 'Get the MavensFLY app' gives only a home-screen shortcut: no install button, nothing works offline, and it promises a 'finder'

- **1. Issue:** 'Get the MavensFLY app' gives only a home-screen shortcut: no install button, nothing works offline, and it promises a 'finder'
- **2. Affected page or component:** 'Install the app ↓' in the phone menu and 'Get the app ↓' in the footer on 167 pages; manifest.json; icons
- **3. Responsible specialist:** Mobile & Responsive (Agent 16)
- **4. Actual evidence:** Read manifest.json and the install panel in index.html; asked Chromium on the local copy what it makes of them (/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/pwa.cjs): the manifest is valid, Chromium reports no installability errors, and the four icons (192 and 512 px, plain and maskable) load. Service workers registered: 0; evidence/LIVE.md lines 314-316 show /service-worker.js, /sw.js and /flutter_service_worker.js all return 404 on the live site. No script listens for the browser's install offer (no 'beforeinstallprompt' anywhere in assets/js). So what a visitor gets is this: a panel with written instructions to use the browser's own menu; if they follow them, an icon on the home screen that opens the same website without the address bar. With no signal there is nothing stored to show, so the phone would show its own 'no connection' page (expected from the missing service worker; not tested on a device). There are no notifications and no saved bookings. The panel says the app 'opens straight into the finder'; the word 'finder' appears nowhere else on the page and the app opens the home page (start_url '.'). The icon is the full 'Mavens FLY — Travel and Tours' wordmark on white, which at home-screen size (about 48-60 px) is too small to read (my judgement from the 192 px file, not a device test). Screenshot: /tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16/shots/install-sheet-360x800.png.
  - `site:index.html:514` — "Installs to your home screen and opens like an app — no app store, no account needed."
  - `site:index.html:518` — "It launches full-screen, without the browser address bar, and opens straight into the finder."
- **5. Current condition:** The site says 'Get the MavensFLY app'. What exists is 'Add to Home screen'. The last line of the panel is honest about it ('The installed app is our website, installed'), but the heading and the menu label promise more.
- **6. Why it is a problem:** A customer who 'installs the app' and opens it in Makkah with no data sees an error page, at the moment they most need the office number. A promise that under-delivers costs trust; the label also takes one of only seven places in the phone menu.
- **7. Recommended solution:** Choose one. (a) Honest wording, 30 minutes: rename to 'Add MavensFLY to your home screen', replace 'finder' with 'the home page', and move the link from the menu to the footer only. (b) Make it worth the name, about a day: see A16-15 (offline page with the office number, a real Install button on Android, a simple square icon). Until (b) is done, do (a).
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Customers are not promised an app that is not there; the menu slot can go to Tours or Hajj instead.
- **10. Expected technical or SEO benefit:** Wording matches what the manifest actually delivers.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 2 not yet re-checked (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged with the opportunity to build a real offline app. Ruling: take the 30-minute honest rename ('Add MavensFLY to your home screen'). Building an offline app is not accepted now; nothing in the audit shows demand for it. Downgraded from Medium.
- **Merged from:** A16-07 (Mobile & Responsive): 'Get the MavensFLY app' gives a home-screen shortcut to the website: no install button, nothing works offline, and it promises a 'finder'; A16-15 (Mobile & Responsive): Opportunity: make the home-screen version worth installing — an offline page with the office number, a real Install button, a readable icon

### M-136 — Home page is 15 phone screens long: the three package cards alone take about three screens

- **1. Issue:** Home page is 15 phone screens long: the three package cards alone take about three screens
- **2. Affected page or component:** Home page (/)
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Today's page measured in evidence/SWEEP.md: 15.2 phone screens long; evidence screenshots home--mobile-s01.jpg to -s19.jpg and home--desktop-s01.jpg to -s11.jpg. Problems it answers: A04-01, A04-03, A04-04, A04-10 and the navigation gaps in A01-06.
  - `evidence:SWEEP.md:27` — "| `/` | 15.2 | 66 | 34 | 11 | 94 | 17% | yes | 0 | img /assets/kaaba-hero.jpg |"
- **5. Current condition:** The home page has the right ingredients in a sensible order: hero, enquiry card, trust points, three Umrah cards, tours, why us, Ramadan, services, steps, office, questions. It is long on a phone (15 screens), the three package cards take about three screens on their own, and on desktop the third package is laid out differently from the first two.
- **6. Why it is a problem:** The home page should let a first-time visitor understand the offer, see prices and start a chat within two thumb-scrolls, and should look like one considered design rather than a stack of blocks.
- **7. Recommended solution:** PHONE (390 px), top to bottom: 1 top bar and header as now (add a WhatsApp icon button beside the menu). 2 Hero, max 560 px: clean photo band 240 px; navy panel with label, headline (34/40, up to 3 lines), one sentence up to 140 characters, a green WhatsApp button and a white outline 'See Umrah packages' button, both full width. 3 Enquiry card (keep as is), its top edge visible in the first screen. 4 Proof strip, 2 x 2: registration with its number, office address, 'price confirmed before you pay', visa countries; only items the owner can prove (A01-11). 5 Umrah packages: a sideways-swipe row of three equal cards with the next card peeking, then 'See all Umrah packages'. 6 Ramadan band (seasonal): photo, bottom-up tint, two price pills, white button. 7 Tours: swipe row of photo cards (A04-10). 8 Other services: 2 x 2 compact tiles with icon, title, one line. 9 How it works: three numbered steps in one card joined by a line. 10 Visit us: new office photo, address, map link, hours, two buttons. 11 Four questions and a link to all. 12 Footer with the gutter fixed. Target length about 9 screens. DESKTOP (1440 px, 1160 px content): 1 header with Tours and Hajj added to the menu. 2 Hero 600 px: text in the left six columns (headline 56/60, sentence 18/30 up to 52 characters per line, two buttons side by side), photograph filling the right half with a soft fade toward the text; enquiry bar overlapping the bottom edge (keep). 3 Proof strip, four across. 4 Three equal Umrah cards in one row so they can be compared line by line; VIP keeps its navy treatment and 'Most comfortable' chip. 5 Ramadan band 360 px. 6 Four tour cards and a link. 7 Four service tiles. 8 Steps in three columns. 9 Office: photo in 5 columns, details in 7. 10 Questions left, contact card right. 11 Footer. Correction from the independent re-check: As written, except the phone hero headline: at 34 px today's wording takes four lines in the 350 px column, so either the owner approves a shorter headline (see A14-04, A08-13) or the limit is four lines. Mock up both.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** A first screen that sells, a shorter page, and package cards that can be compared at a glance.
- **10. Expected technical or SEO benefit:** Roughly 40% less scrolling on phones; reuses existing blocks, so it is a restyle, not a rebuild.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Fixed; live since 3 December 2026 (release 2, approval pack B3)
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The designer's full home-page layout. The specialist says the page 'has the right ingredients in a sensible order', so a full rebuild is not accepted. Its first screen (M-026) and tours (M-082) have their own proposals; the proof strip and package cards are proposal B3.
- **Source:** A04-15

### M-137 — No WhatsApp button looks like WhatsApp: all use the same navy or outline style with no WhatsApp mark

- **1. Issue:** No WhatsApp button looks like WhatsApp: all use the same navy or outline style with no WhatsApp mark
- **2. Affected page or component:** Every WhatsApp button and link: home hero 'WhatsApp Enquiry', 'WhatsApp us', 'WhatsApp enquiry' on package pages, 'Enquire on WhatsApp' on visa cards, the top bar and footer links
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Read in the stylesheet and the screenshots: WhatsApp buttons use the same navy or outline style as every other button and carry no WhatsApp mark (home--desktop-fold.jpg, package__umrah-economy-15--desktop-s01.jpg). The stylesheet defines a WhatsApp green (--wa) and never uses it: a search of all HTML, CSS and script files finds the value only on the line that defines it. This is a recommendation, not a fault.
  - `site:assets/css/site.css:10` — "--wa:#1FAD53;"
- **5. Current condition:** A visitor has to read the label to learn that a button opens WhatsApp. On package pages 'Book this package' (a form) and 'WhatsApp enquiry' (a chat) look like the same kind of button in two colours.
- **6. Why it is a problem:** In Pakistan the green WhatsApp mark is the most recognised 'talk to a person now' signal there is. Using it makes the main action obvious at a glance and separates 'chat with us' from 'fill in a form'.
- **7. Recommended solution:** One WhatsApp button style, used only for actions that open WhatsApp: the WhatsApp mark at 20 px on the left, label in 16 px bold. Two colour options for the owner to choose from in mock-ups: (a) bright green #25D366 with navy text #102748 (7.5 to 1); (b) deep green #1A7A4C with white text (5.3 to 1). Do not use white text on the existing --wa green: that pair is only 2.9 to 1. Follow WhatsApp's published brand rules for the mark. All other buttons stay navy.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** The quickest route to a sale is recognisable instantly on every page.
- **10. Expected technical or SEO benefit:** Puts an existing unused colour token to work; a single, consistent component for the 1,098 WhatsApp links counted by the analytics specialist (A18-02).
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from Medium: a preference, not a fault. Option B of the home-page proposal (M-026) already shows a green WhatsApp button; decide there.
- **Source:** A04-13

### M-138 — The palette is one cool hue: every colour is navy or blue

- **1. Issue:** The palette is one cool hue: every colour is navy or blue
- **2. Affected page or component:** Site-wide colour (assets/css/site.css tokens); Umrah tier cards; the Ramadan band
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** evidence/SWEEP.md lists 14 text colours and 15 background colours in use; apart from white all are navy, blue or blue-grey. In the stylesheet the variables named 'gold' hold blue values. A note in the stylesheet records that the brand colours #102748 and #004577 are locked. This is a brand decision for the owner, not a fault. Correction from the independent re-check: Add: the console repository records an owner directive of 7 July 2026, 'no yellow/gold fonts; premium white + deep blue + navy' (lib/core/design/tokens.dart lines 31-33). The variables named 'gold' hold blues because of that decision.
  - `site:assets/css/site.css:7` — "--gold700:#0052A6; --gold600:#0063BE;"
  - `site:assets/css/site.css:4` — "the locked brand is #102748/#004577"
- **5. Current condition:** Navy and blue are used with discipline and match the logo. The result is calm and trustworthy, but also cool and corporate, closer to a bank than to a pilgrimage or a holiday, and the VIP package, the Ramadan offer and an ordinary section all look alike.
- **6. Why it is a problem:** One warm accent, used sparingly, is the usual way premium travel and hospitality brands add warmth and mark what is special, without changing the brand colours.
- **7. Recommended solution:** Keep navy and blue exactly as they are. Default to option A: no new colour; warmth comes from photography (A04-06). Do not mock up gold text: the owner ruled it out on 7 July 2026. If the owner wants tiers and seasons told apart, show one mock-up that stays inside his rule - a sand background (#FBF7EF, navy text 14.0 to 1) for Umrah sections and the existing light blue for VIP and Ramadan labels. Gold labels may be shown only if the owner himself asks to reopen that decision.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** A little warmth and a visible 'premium' cue for the VIP tier and seasonal offers, with the brand unchanged.
- **10. Expected technical or SEO benefit:** A defined accent role prevents ad-hoc colours appearing later.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Not accepted as a need. The specialist calls the present palette calm, trustworthy and matched to the logo; a warm accent is a matter of taste and only an optional mock-up.
- **Source:** A04-19

### M-139 — The two analytics events that exist are thin: bookings and visa applications share one name and carry no value

- **1. Issue:** The two analytics events that exist are thin: bookings and visa applications share one name and carry no value
- **2. Affected page or component:** assets/js/mf-analytics.js, mf-booking.js, mf-visa.js, mf-plan.js, mf-enquiry.js
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** Local test on http://127.0.0.1:8188 (scratch folder agents/18, scripts/event_test.js, tests E1 to E3), data layer pushes captured: {event:'booking_submit', package_id:'umrah-economy-15'} for a PKR 570,000 package booking; {event:'booking_submit', package_id:'visa-turkey'} for a PKR 24,000 visa application; {event:'generate_lead', service:'trip-planner'}. No value, currency, traveller count, payment method or reference. The old app used different parameter names (package and form: lib/core/analytics.dart lines 42 and 48), so any report built on those names will not fill.
  - `site:assets/js/mf-analytics.js:33` — "MF.analytics.event('booking_submit', { package_id: packageId || '' });"
  - `site:assets/js/mf-visa.js:164` — "MF.analytics.bookingSubmit(doc.packageId);"
- **5. Current condition:** Both events fire once, and only after the database confirms the save, which is right. But a visa application and a package booking are the same event, and neither says how much it is worth.
- **6. Why it is a problem:** Without a value you can count conversions but not weigh them: one VIP Umrah booking and one e-visa look the same. Without separate names you cannot set separate goals for packages and visas.
- **7. Recommended solution:** Keep the fire-after-save rule. Rename the visa event to visa_application_submit; add value (the total already calculated as totalPkr), currency 'PKR', travellers, payment_method and the MF-REQ reference to both; add the form name to generate_lead. Register package_id and service as custom dimensions in GA4.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** Reports can show rupees per channel and separate package bookings from visa applications.
- **10. Expected technical or SEO benefit:** Events follow GA4 conventions (value, currency, a unique reference for de-duplication) and stay stable for later ad-platform use.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from Medium: nothing receives the events until M-027 is done. Refine them in the same change.
- **Source:** A18-10

### M-140 — Outside code on every page: Tag Manager can run anything its users publish, including on the page that shows the bank accounts

- **1. Issue:** Outside code on every page: Tag Manager can run anything its users publish, including on the page that shows the bank accounts
- **2. Affected page or component:** All 168 pages (Google Tag Manager snippet and frame); 26 form pages (Firebase code from Google's CDN); Google Fonts stylesheet
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** Source scan of all 174 HTML files and assets/js: scripts come from the site itself (15 files in /assets/js) plus three outside sources. (1) www.googletagmanager.com: the Tag Manager snippet is on 168 pages (index.html lines 14-19) and loads gtm.js on every page view. Its container is empty today (A18-01), but whatever is published in that container tomorrow runs on every page with full access to the page, including the booking page that shows the bank accounts and receives passport files. (2) www.gstatic.com: mf-firebase.js lines 35 and 63-64 load Firebase 10.14.1 with import() at the moment a customer submits. The version is pinned, which is good; an import() cannot carry an integrity check, and if that host is blocked or slow the form cannot save (A17-04, scenario S1). (3) fonts.googleapis.com and fonts.gstatic.com: the Montserrat and Nunito fonts. No script or stylesheet tag on the site has an integrity attribute (none is possible for these three). No other outside script host was found. This is a risk to manage, not a fault: who can publish in the Tag Manager account is not known to me.
  - `site:assets/js/mf-firebase.js:35` — "var FIREBASE_CDN = 'https://www.gstatic.com/firebasejs/10.14.1/';"
  - `site:index.html:13` — "googletagmanager.com/gtm.js?id="
- **5. Current condition:** Three Google services supply code or styles to the pages. One of them, Tag Manager, exists precisely to let someone add scripts without touching the website's files.
- **6. Why it is a problem:** Whoever controls the Tag Manager login controls what every visitor's browser runs. A stolen Google password, or a freelancer who still has publish rights, could change the account numbers shown on the payment page or copy what customers type, and no file in the repository would change.
- **7. Recommended solution:** (1) Owner: in Tag Manager, Admin, User Management, list who has access; keep Publish for one or two people; turn on 2-step verification for those Google accounts. (2) Ship the content policy in A17-01; it blocks inline and unknown-host scripts, which removes most of what a rogue tag could do, though not everything. (3) Optional and only with a test: to self-host Firebase 10.14.1, copy firebase-app.js and firebase-firestore.js into /assets/js AND change the import line at the top of firebase-firestore.js from the full gstatic address to './firebase-app.js' (the console repository's web/vendor/firebase/ copies show the pattern). Make one real save on a staging project before removing www.gstatic.com from the policy; a plain copy without that edit breaks every form save. (4) Optional: self-host the two fonts. Keep the versions pinned as they are.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** A lost password or a careless tag cannot quietly change payment details or copy customer data.
- **10. Expected technical or SEO benefit:** Fewer third-party origins at submit time, a tighter script allow-list, controlled publishing rights.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from Medium: Tag Manager is a standard tool and is not being replaced. The action accepted is the access review and two-step verification on the Google accounts that can publish.
- **Source:** A17-10

### M-141 — No plan for a security problem: the security page has two unfinished owner tasks and no monitored contact

- **1. Issue:** No plan for a security problem: the security page has two unfinished owner tasks and no monitored contact
- **2. Affected page or component:** SECURITY.md in the console repository; the business's incident process
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** SECURITY.md lines 19-22: 'TODO(owner): add a monitored security email here'. Lines 38-41: 'TODO(owner): confirm the acknowledgement + fix-time expectations'. The only contact given is the sales WhatsApp number. The domain has no MX record (A17-08), so a security@ address could not receive mail today. I found no document in docs/ that says what to do if customer data is exposed, a staff phone is lost or the owner's Google account is taken over; docs/ROLLBACK-RUNBOOK.md covers a bad release only and states that it does not restore data (lines 30-35). The site has no /.well-known/security.txt (not in the repository).
  - `console:SECURITY.md:19` — "`TODO(owner)`: add a monitored security email here"
  - `console:docs/ROLLBACK-RUNBOOK.md:32` — "It does **not** roll back Firestore data."
- **5. Current condition:** If someone finds a hole, or something goes wrong, there is no agreed person, address or first step.
- **6. Why it is a problem:** In the first hour of an incident the cost is decided by whether people know what to do. Writing one page now costs an hour.
- **7. Recommended solution:** Write a one-page 'if something goes wrong' sheet and keep it in docs/ and on the owner's phone: who decides, how to sign every staff account out (disable the account in the Staff screen; change the Google password), how to pause the public forms (one rules change: set the public creates to false and publish), how to roll back the site, who the hosting contact is, and which customers to tell and how. Finish the two TODO lines in SECURITY.md with a mailbox that is really read. Optional: publish /.well-known/security.txt with that contact.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** A problem is contained in minutes by following a page instead of improvised over hours.
- **10. Expected technical or SEO benefit:** A documented kill-switch for public writes and a tested sign-out procedure.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** A one-page sheet; small.
- **Source:** A17-12

### M-142 — The API's per-visitor limits may be counting Cloudflare's address instead of the visitor's; needs one check

- **1. Issue:** The API's per-visitor limits may be counting Cloudflare's address instead of the visitor's; needs one check
- **2. Affected page or component:** server/app.js (limits on /trackRequest and /campaign/track) behind Cloudflare and the Coolify proxy
- **3. Responsible specialist:** Security & Reliability (Agent 17)
- **4. Actual evidence:** server/app.js line 227 trusts exactly one proxy hop, and its comment names one proxy (Coolify's Traefik). Public DNS on 2 December 2026 shows api.mavensflytravel.com resolving to Cloudflare addresses, and https://api.mavensflytravel.com/healthz answers with 'server: cloudflare' (scratchpad/agents/17/dns-checks.txt and live-headers-2.txt). So there are two hops in front of the app. With one trusted hop the address the app sees can be Cloudflare's server rather than the customer's, depending on how the Coolify proxy is set up, which I cannot see. The tracker limit is 30 lookups a minute per address (line 628). If the address is Cloudflare's, many customers share one allowance and an abuser is not limited individually. Not confirmed: this is a reading of the code and the DNS, not a test.
  - `console:server/app.js:227` — "app.set("trust proxy", 1);"
  - `console:server/app.js:628` — "if (lb.n > 30) {"
- **5. Current condition:** The Track page and campaign counters are protected by a per-address limit whose address may be the wrong one.
- **6. Why it is a problem:** If wrong, two things follow: on a busy day genuine customers are told 'too many lookups', and the limit that is meant to slow down someone guessing phone numbers on the Track page does little.
- **7. Recommended solution:** Developer, 15 minutes: add a temporary log line that prints req.ip and the CF-Connecting-IP header for one request from a phone and compare. If they differ, read the visitor address from CF-Connecting-IP when the request arrives from Cloudflare, and have whoever manages the server accept web traffic only from Cloudflare (already advised in A05-13) so that header cannot be forged. Also consider a Cloudflare rate-limiting rule on /trackRequest as a second layer (owner's Cloudflare account).
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** Genuine customers are not wrongly blocked from tracking, and number-guessing on the Track page stays slow.
- **10. Expected technical or SEO benefit:** Rate limits keyed on the true client address.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** A suspicion the specialist could not confirm; a 15-minute check for a developer.
- **Source:** A17-13

### M-143 — Recommended: a small intake service between the public forms and the database

- **1. Issue:** Recommended: a small intake service between the public forms and the database
- **2. Affected page or component:** assets/js/mf-*.js on the public site; server/app.js in this repository; firestore.rules
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** Today the browser writes to the database directly (A05-06), issues its own reference and time (A05-07) and sends files as text (A05-08). The API server already exists, already runs on the same host and already serves the tracker to the public site at /trackRequest with its own limits, and counts campaign page views at /campaign/track with a per-visitor limit, so the pattern and the hosting are in place. server/app.js has no public route that accepts a booking or an enquiry today.
  - `console:server/app.js:653` — "app.get("/trackRequest", track);"
  - `console:server/app.js:2366` — "app.post("/campaign/track", async (req, res, next) => {"
- **5. Current condition:** Public forms talk to the database directly from the customer's phone. Reading the tracker already goes through the API server.
- **6. Why it is a problem:** Putting writes behind the same server fixes several problems at once: every record is checked, numbered and time-stamped by the business's own code, files go to file storage, abuse can be limited, and the public pages no longer need the database library.
- **7. Recommended solution:** Add three public routes to the existing API (booking, visa application, enquiry). Each checks the fields, limits requests per address, stores files in file storage, stamps the time, issues the reference and answers with it. Keep today's reference format unless the owner approves a new one; uniqueness can be had by checking the number is free before answering. The website shows 'Booking received' only after that answer (A05-02). Run it side by side with the current path on staging and switch one form at a time. Close public writes in firestore.rules only after every other writer (old storefront, campaign form) has been retired or moved, and with the rule tests green. Keep the WhatsApp fallback exactly as it is.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** Bookings are checked, numbered and stored by the business's own server, so they are reliable and hard to abuse.
- **10. Expected technical or SEO benefit:** One validated write path; unique server-issued references; files out of the database; a smaller, simpler public site.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: Mavensflymainwebsitenew
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Downgraded from Medium and not accepted for now: it would replace a save path that works and changes a backend contract. Tightened database rules (M-029) and the save-then-confirm fix (M-002) come first; revisit if those prove insufficient.
- **Source:** A05-20

### M-144 — Recommended: build images away from the server that serves customers, and pin the nginx version

- **1. Issue:** Recommended: build images away from the server that serves customers, and pin the nginx version
- **2. Affected page or component:** Coolify build settings for the three applications; MavensflyHTML Dockerfile
- **3. Responsible specialist:** Technical Architecture & System (Agent 05)
- **4. Actual evidence:** This repository's deploy guide says the console's Flutter build runs in a container on the Coolify server and recommends 4 GB of memory for that reason; the README says the API runs on the same server as the site. The public site's Dockerfile uses the moving tag nginx:alpine, so two builds on different days can contain different nginx versions. I could not see the Coolify dashboard, so server size and whether builds affect visitors were not measured.
  - `console:docs/COOLIFY-DEPLOY.md:52` — "4 GB recommended because the Flutter build runs in a container) with a **public"
  - `console:README.md:15` — "| `server/` (Node/Express) | Coolify, same server as the site |"
- **5. Current condition:** According to the repository's documents, the same server that answers customers also compiles the staff console for several minutes on each console release. The public site's image is built from whatever nginx version is current that day.
- **6. Why it is a problem:** A heavy build can slow or interrupt the public site and the API while it runs. An unpinned base image means a rebuild of unchanged code can behave differently.
- **7. Recommended solution:** Build the images in GitHub Actions and let Coolify pull the finished image, or give builds their own small server. Pin the base image to a version (for example nginx:1.27-alpine) and update it on purpose once a month. Confirm the current set-up with whoever manages Coolify first.
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** Publishing the staff console can never slow down the public website.
- **10. Expected technical or SEO benefit:** Reproducible images and build load kept off the production host.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: Coolify
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Based on the repository's documents; the specialist asks that the present set-up be confirmed with whoever manages Coolify first.
- **Source:** A05-21

### M-165 — The fact sheet written for AI engines (llms.txt) was lost in the move and the plan still says it is live; no AI provider says it reads one

- **1. Issue:** The fact sheet written for AI engines (llms.txt) was lost in the move and the plan still says it is live; no AI provider says it reads one
- **2. Affected page or component:** /llms.txt (404 today), web/llms.txt in this repository, docs/SEO-PLAN.md
- **3. Responsible specialist:** AIO & AI Search Readiness (Agent 11); Generative Engine Optimization (Agent 10)
- **4. Actual evidence:** A10-08 records that llms.txt was lost in the move. My lane adds the honest value of the file. Read on 3 Dec 2026: Google's 'AI features and your website' page says 'You don't need to create new machine readable files, AI text files, markup, or Markdown to appear in Google Search' and that creating llms.txt 'will neither harm nor help', 'as Google Search ignores them'. OpenAI's crawler page (developers.openai.com/api/docs/bots), Anthropic's crawler article and Perplexity's crawler page each describe robots.txt as the control and do not mention llms.txt as something their crawlers read. An industry study found by search the same day (Ahrefs, 137,000 sites) is titled '97% of llms.txt Files Never Get Read'; I did not check its method. Second point: the stored file must not be published as it is. It gives Ramadan 2027 as '18 February to 19 March 2027'; the website says 8 February to 9 March 2027 on every page that mentions it. It also repeats the instalment figures (PKR 220,000 and PKR 55,000), which would make it one more place a price must be changed by hand (A05-03). The plan in docs/SEO-PLAN.md still lists the file as 'served live'. The other five tasks I looked for and found no provider statement supporting: a longer llms-full.txt; Markdown copies of pages; more FAQ, HowTo or 'speakable' markup (Google retired the FAQ display, A09-09); pages written in bulk for AI; paid 'AI submission' services. Google's page says structured data 'isn't required for generative AI search, and there's no special schema.org markup you need to add'.
  - `evidence:LIVE.md:296` — "| `/llms.txt` | 404 | text/html | 11184 | no-cache |"
  - `console:web/llms.txt:17` — "> 18 February to 19 March 2027, subject to the sighting of the moon; Ramadan"
- **5. Current condition:** The file is missing, the plan says it is live, and the stored copy contradicts the website on the Ramadan dates.
- **6. Why it is a problem:** Time is short and this is the item most often sold as an AI quick win. Publishing the stored file would add a wrong Ramadan date to the internet under the company's name; skipping it costs nothing measurable.
- **7. Recommended solution:** Treat llms.txt as optional and last. If the owner wants it back (A10-08): first correct the Ramadan dates to match the website, remove every price and instalment figure (link to the price pages instead), keep it under about 40 lines, and publish it in the same change as the company-facts fix (A10-01). Correct the 'served live' line in docs/SEO-PLAN.md either way. Do not build llms-full.txt, Markdown copies, extra FAQ/HowTo/speakable markup, bulk AI-written pages, or pay for 'AI indexing'. Spend the time on the items colleagues rank higher: one fee per visa (A09-04), dated prices (A09-05, A10-05), direct answers on the page (A09-01).
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Protects the budget for the work that changes what AI assistants say, and stops a wrong Ramadan date being published.
- **10. Expected technical or SEO benefit:** Avoids one more hand-maintained copy of prices and dates; keeps the plan document truthful.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists disagreed. One advised restoring the file as a cheap extra; the other showed that Google says it ignores such files, that no AI provider says it reads them, and that the stored copy gives Ramadan dates ten days later than the website. Ruled for the second: correct the line in the plan now; restore the file only if the owner wants it, after the company facts are approved (M-164), with the dates corrected and no prices in it. Not accepted: llms-full.txt, Markdown copies of pages, speakable markup, bulk AI-written pages or paid 'AI indexing'.
- **Merged from:** A11-04 (AIO & AI Search Readiness): llms.txt and five other fashionable 'AI SEO' tasks: no AI provider says it reads them; do them last or not at all; A10-08 (Generative Engine Optimization): The fact sheet written for AI engines (llms.txt) was lost in the move to the new site: 'not found', while the plan says it is live

### M-166 — robots.txt says 'answers allowed, training blocked', yet lets OpenAI's and Anthropic's training crawlers in and shuts Meta's out

- **1. Issue:** robots.txt says 'answers allowed, training blocked', yet lets OpenAI's and Anthropic's training crawlers in and shuts Meta's out
- **2. Affected page or component:** robots.txt lines 12-76 (public site; the same file is served on the staff address)
- **3. Responsible specialist:** AIO & AI Search Readiness (Agent 11); Generative Engine Optimization (Agent 10)
- **4. Actual evidence:** Read rule by rule against the crawler pages of the providers on 3 Dec 2026. The file has two groups. Group one, 'AI answer engines (explicitly allowed)', lists GPTBot, ChatGPT-User, OAI-SearchBot, PerplexityBot, Perplexity-User, ClaudeBot, Claude-User, Google-Extended and Bingbot. Group two, 'Pure-training crawlers ... blocked', lists CCBot, Bytespider, Applebot-Extended, Amazonbot, Diffbot, cohere-ai, meta-externalagent, MistralAI-Training and GoogleOther. The providers describe three kinds, not two. Search index: OAI-SearchBot ('OAI-SearchBot is for search'), Claude-SearchBot, PerplexityBot, Bingbot. Fetch on a user's request: ChatGPT-User, Claude-User, Perplexity-User. Training: OpenAI's page says 'Disallowing GPTBot indicates a site's content should not be used in training generative AI foundation models'; Anthropic's article describes ClaudeBot as collecting web content that could contribute to training; Google-Extended is Google's switch for use in its Gemini models (not re-read today). The file's own comment (line 50) calls the first group 'retrieval/dual-use', and OpenAI does say one crawl may serve both uses when both of its crawlers are allowed; even so, the provider's stated purpose for GPTBot and ClaudeBot is training. So three training crawlers sit in the 'allowed answer engines' group while other companies' training crawlers are blocked as 'contributing nothing'. Anthropic's search crawler, Claude-SearchBot, is not named at all; it is still allowed by the general rule on line 8. Nothing is broken for visibility: every search and user-request crawler is allowed, and my live requests under those names got the full page (A11-03). The fault is that the file does not do what its own headings say, so the training decision A10-07 puts to the owner is today half applied.
  - `site:robots.txt:12` — "# --- AI answer engines (explicitly allowed for GEO/AIO visibility) ---"
  - `site:robots.txt:13` — "User-agent: GPTBot"
- **5. Current condition:** OpenAI, Anthropic and Google may use the pages for training; Meta, Apple, Amazon and Common Crawl may not. The file presents this as 'answers allowed, training blocked', which is not what it does.
- **6. Why it is a problem:** The owner cannot make the training choice (A10-07) from a file that mislabels it. Whoever edits the file next will trust the headings and may block or allow the wrong crawler.
- **7. Recommended solution:** Keep every current 'Allow'. Re-group the file under three plain headings that use the providers' own descriptions: 1) Search indexes (OAI-SearchBot, Claude-SearchBot, PerplexityBot, Bingbot): always allow. 2) Fetch on a user's request (ChatGPT-User, Claude-User, Perplexity-User): always allow. 3) Training (GPTBot, ClaudeBot, Google-Extended, CCBot, meta-externalagent, Applebot-Extended, Amazonbot, Bytespider and the rest): one decision by the owner for the whole group, allow all or block all. My advice for a small agency that wants to be known: allow all; blocking training does not protect any secret here, since every fact is a public price. Add Claude-SearchBot by name. Remove the pointer to the missing note on line 5 or restore the note (A11-03). Blocking GPTBot would not remove the site from ChatGPT search; OpenAI's page says each setting is independent.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** One clear, deliberate decision on AI training instead of an accidental half-and-half, and a file the next person can edit safely.
- **10. Expected technical or SEO benefit:** robots.txt grouped by documented crawler purpose; Claude-SearchBot named; comments match behaviour.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked; 1 confirmed with corrections (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists, one file. Nothing is broken: every search and answer crawler is allowed by name and all tested crawlers received the page. What is wrong is the labelling, and behind it one decision the owner has not been asked to make: may AI companies train on the site's text, yes or no, for all of them alike. Both specialists lean to 'allow', one noting that Meta's assistant sits inside WhatsApp; ruled as the owner's choice, with no measurable result promised either way. The staff address needs its own 'keep out' file (M-100).
- **Merged from:** A11-08 (AIO & AI Search Readiness): robots.txt sorts crawlers into 'answer engines' and 'training', but files GPTBot and ClaudeBot on the wrong side by their owners' own words; A10-07 (Generative Engine Optimization): robots.txt shuts out Meta's AI crawler and Common Crawl as 'contributing nothing to AI answers'; worth a second look for a WhatsApp business

### M-167 — Cloudflare's AI-crawler switch cannot be seen from outside and has interfered before; all 12 test requests got in, but it needs one look

- **1. Issue:** Cloudflare's AI-crawler switch cannot be seen from outside and has interfered before; all 12 test requests got in, but it needs one look
- **2. Affected page or component:** Cloudflare account for mavensflytravel.com (AI bot settings, managed robots.txt); robots.txt lines 4-6
- **3. Responsible specialist:** AIO & AI Search Readiness (Agent 11)
- **4. Actual evidence:** What I could test: on 3 Dec 2026 I requested https://mavensflytravel.com/visas/uae once under each of 12 crawler names (OAI-SearchBot, ChatGPT-User, Claude-User, Claude-SearchBot, Perplexity-User, DuckAssistBot, Applebot, meta-externalagent, meta-externalfetcher, Amazonbot, CCBot, Bytespider). All 12 received status 200 and a page byte-for-byte identical to the file in the repository (results in live/bots.txt in my scratch folder). LIVE.md lines 406-414 show the same for GPTBot, ClaudeBot and PerplexityBot. The robots.txt served today is identical to the repository file, with no block added by Cloudflare. What I could not test: my requests came from a data-centre address using the crawler's name only. Cloudflare can treat a genuine, verified crawler differently from a look-alike, and its dashboard is not available to me. Why it needs a look: robots.txt itself records that Cloudflare used to add its own block to the file and refers to a note, ROBOTS-CLOUDFLARE-FIX.md; that note exists in neither repository (searched both). Cloudflare's change log of 1 July 2026 (read 3 Dec 2026) describes new AI controls that sort crawlers into Search, Agent and Training, each set to allow, block, or block on pages with adverts, with new defaults for domains added from 15 September 2026. That page does not say how existing domains were treated.
  - `site:robots.txt:5` — "# prepending its Managed robots.txt block (see ROBOTS-CLOUDFLARE-FIX.md §5)."
  - `evidence:LIVE.md:406` — "| GPTBot | `/` | 200 | 31319 | cloudflare |"
- **5. Current condition:** Everything measurable says AI crawlers get in. The one control that could silently shut them out sits in an account I cannot see, has interfered before, and the written instructions for it are gone.
- **6. Why it is a problem:** If a Cloudflare switch blocks AI search or agent crawlers, the careful robots.txt is worthless and nobody would notice: no error appears on the site.
- **7. Recommended solution:** Owner, 5 minutes in Cloudflare, send two screenshots: 1) Security > Settings > the AI bot policy screen (older name 'Block AI bots'; newer name 'Configure AI bot traffic policies'): Search and Agent should be 'allow'; Training is the owner's choice (see A10-07). 2) The managed robots.txt switch: it should be off, as the comment in robots.txt requires. While there, open the AI crawler report (called 'AI Crawl Control' when last documented): it lists which AI crawlers really visited and how often, which is the only crawl record this audit has no access to. Then write the settings down in docs (a short CLOUDFLARE-AI-SETTINGS.md) and correct the pointer in robots.txt line 5.
- **8. Priority:** Low — Needs information from the owner
- **9. Expected business benefit:** Certainty that ChatGPT, Perplexity, Claude and Copilot can read the site, and a first real count of which of them do.
- **10. Expected technical or SEO benefit:** Closes the only unverified layer between crawlers and the pages; documents a setting that has already caused one fault.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Cloudflare
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Lowered from Medium to Low: all twelve crawler names tested received the full page and robots.txt is served unaltered, so there is no sign of a fault today. The tests could not imitate a genuine, verified crawler, which is why the setting still needs a five-minute look in the owner's Cloudflare account, in the same sitting as M-095. The repair note the site points to is missing and should be rewritten once the settings are known.
- **Source:** A11-03

### M-168 — Nothing measures AI visibility: what assistants say about MavensFLY, which AI crawlers visit and whether a chat sent a visitor are unknown

- **1. Issue:** Nothing measures AI visibility: what assistants say about MavensFLY, which AI crawlers visit and whether a chat sent a visitor are unknown
- **2. Affected page or component:** ChatGPT, Google Gemini and AI Overviews, Microsoft Copilot, Meta AI in WhatsApp, Perplexity
- **3. Responsible specialist:** Generative Engine Optimization (Agent 10); AIO & AI Search Readiness (Agent 11)
- **4. Actual evidence:** Not measured. I have no access to these assistants as a user in Pakistan sees them, and no Search Console or Bing Webmaster account is connected (A08-16), so I cannot see whether any assistant has ever shown or cited the site. The one data point I have is the AI summary written by my own search tool on 3 Dec 2026, which said it could not confirm the company exists (A10-06). The project's plan names this goal ('AI answer engines (ChatGPT, Gemini, Perplexity, Google AI Overviews)', docs/SEO-PLAN.md line 4) but records no baseline.
  - `console:docs/SEO-PLAN.md:4` — "and AI answer engines (ChatGPT, Gemini, Perplexity, Google AI Overviews)."
- **5. Current condition:** Nobody knows what an assistant answers when a customer asks about the company or about Umrah from Lahore, so nobody can tell whether any of this work is helping.
- **6. Why it is a problem:** Without a starting point every later change is guesswork. The check costs nothing and only the owner, on a Pakistani phone, sees what his customers see.
- **7. Recommended solution:** Once now, then on the first of each month, the owner asks each assistant he can reach (Meta AI inside WhatsApp, ChatGPT, Gemini or Google's AI answer, Copilot) the same eight questions and saves a screenshot of each answer: (1) What is MavensFLY Travel & Tours? (2) Is MavensFLY Travel and Tours in Lahore a registered travel agency? (3) Which travel agencies in Township, Lahore arrange Umrah? (4) How much does a 15-day Umrah cost from Lahore? (5) Umrah visa requirements for Pakistanis? (6) Which vaccinations do Pakistanis need for Umrah? (7) Best time to go for Umrah from Pakistan? (8) The same as question 4 in Roman Urdu: 'Lahore se 15 din ka Umrah kitne ka hai?'. Note for each: was MavensFLY named, were the facts right, which sites were cited. Keep the screenshots in one folder. This is reading only: do not type the company's phone number or any customer detail into an assistant.
- **8. Priority:** Low — Needs information from the owner
- **9. Expected business benefit:** The owner sees with his own eyes what customers are told about his company, and can watch it change month by month.
- **10. Expected technical or SEO benefit:** A repeatable baseline for AI visibility where no tool or account currently provides one.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: None
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed; 1 not yet re-checked (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two lanes, one gap: there is no starting figure, so no later 'AI' claim could be proved or disproved. Lowered from Medium to Low and placed after Search Console (M-020) and Analytics (M-027), which matter more today. Accepted: the eight-question check on the owner's own phone once a month, and the free Bing and Cloudflare reports once those accounts are open (M-169, M-167). No paid 'AI visibility' tool is recommended.
- **Merged from:** A10-11 (Generative Engine Optimization): What the AI assistants say about MavensFLY today is unknown: the owner can find out in ten minutes with eight questions; A11-06 (AIO & AI Search Readiness): Nothing measures AI today: which crawlers visit, whether any assistant cites the site, or whether a chat sent a visitor

### M-169 — Bing shows no sign of being set up: no ownership tag or file on the site; it is a five-minute import from Google Search Console

- **1. Issue:** Bing shows no sign of being set up: no ownership tag or file on the site; it is a five-minute import from Google Search Console
- **2. Affected page or component:** Bing Webmaster Tools (also feeds Microsoft Copilot answers); site root of mavensflytravel.com
- **3. Responsible specialist:** Google Search & Indexing (Agent 12)
- **4. Actual evidence:** 0 of 174 HTML files contain a Bing ownership tag (msvalidate.01). My requests on 3 December 2026: https://mavensflytravel.com/BingSiteAuth.xml returned 404, and the IndexNow key file from the old project returned 404 (A07-19; restored in batch 1, not yet live). The public DNS lookup of the domain's text records showed a Google ownership record and a mail record only. Bing can also be verified through a DNS alias I cannot see, or by importing from Search Console, so this is 'no sign found', not proof it was never done. The owner's task list files it as 'optional but easy' (docs/OWNER-TODO.md line 169-170) and no note records it as done. robots.txt already welcomes Bingbot by name and live.json shows a Bingbot-labelled request receiving the same 200 page as a visitor.
  - `console:docs/OWNER-TODO.md:170` — "Import from Google Search Console"
  - `site:robots.txt:78` — "Sitemap: https://mavensflytravel.com/sitemap.xml"
- **5. Current condition:** The site is technically open to Bing, but as far as the project shows nobody has told Bing it exists or can see what Bing has done with it.
- **6. Why it is a problem:** Bing is a small share of searches in Pakistan (share not measured), but its index also feeds Microsoft Copilot, and the site's robots.txt shows the owner wants to be found by answer engines. Setting it up is a five-minute job that reuses the Google verification.
- **7. Recommended solution:** After the Search Console check: open bing.com/webmasters, sign in, choose 'Import from Google Search Console', pick mavensflytravel.com and confirm the sitemap came across. Screenshot the 'Site Explorer' page count after a week. Publish batch 1 so the IndexNow key file is back; a later publish step can then notify Bing of changed pages (A07-19).
- **8. Priority:** Low — Recommendation
- **9. Expected business benefit:** A second source of free search visitors and presence in Copilot answers for almost no effort.
- **10. Expected technical or SEO benefit:** Second crawl and index report to cross-check Google's; IndexNow gives same-day pickup of changed pages on Bing.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: Other
- **12. Approval required:** Yes: needs your Google, Cloudflare, Coolify, Firebase or other account
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** 'No sign found', not proof it was never done: Bing can also be verified in ways that cannot be seen from outside. Kept separate from the business listings (M-148): this is the webmaster account, which also feeds Microsoft Copilot. Do it after the Search Console check (M-020); the fast-notify key file returns with batch 1 (M-120). Bing's share of searches in Pakistan was not measured.
- **Source:** A12-08

### M-177 — The visa form drops an attached receipt if the payment choice is switched, then says the receipt is with the verification team

- **1. Issue:** The visa form drops an attached receipt if the payment choice is switched, then says the receipt is with the verification team
- **2. Affected page or component:** All 19 /apply-visa/<country> pages: step 3 (payment) and the result screen
- **3. Responsible specialist:** Chief Auditor QC: functional flow testing (Agent QC)
- **4. Actual evidence:** Local copy http://127.0.0.1:8188, 390 px and 1440 px, script v4.cjs in the QCv scratch folder, save simulated with the site's test hook (mf-firebase.js line 40; nothing left the browser). Steps on /apply-visa/uae: number 0300 1234567, Continue; tick 'send documents on WhatsApp', Continue; tap 'Bank transfer now'; attach a 90 KB JPG receipt (tick shown: '✓ ok-receipt-90kb.jpg (90 KB)'); tap 'Decide with our team (recommended)' (the bank box and the receipt box disappear); Submit. Result at both widths: 'Application received!' and 'Your receipt and documents are with our verification team — you will get a WhatsApp confirmation shortly.' The record written held receiptUrl 'Payment: decide with team after quote' and no receipt image; 2 writes in total (the application and the 'Documents via WhatsApp' note). Cause: the result text is chosen by whether a file sits in the hidden receipt box (group-e.js line 272), while the save step ignores that file whenever 'decide with our team' or 'cash' is selected (mf-visa.js lines 115-119). With 'Cash at our Lahore office' selected the receipt is dropped in the same way, but the result text speaks of cash, so only the 'decide with our team' case tells the customer something untrue. Not measured: how often a visitor switches option after attaching.
  - `site:assets/js/group-e.js:272` — ":(avPayLater&&!geFileOK(ge$('avReceipt'),'eAvReceipt','pAvReceipt'))"
  - `site:assets/js/mf-visa.js:117` — "? Promise.resolve('Payment: decide with team after quote')"
- **5. Current condition:** A customer who attaches a transfer receipt and then taps 'Decide with our team' (it is labelled 'recommended') is told the receipt is with the verification team. The receipt was never sent; the record says the payment is still to be decided.
- **6. Why it is a problem:** The customer has paid and believes the office holds the proof. Staff see an application with no receipt. That is an argument about money at the start of the relationship. The exposure is small today because the 19 pages have no links to them, but colleagues recommend linking them.
- **7. Recommended solution:** Make the screen and the save agree, without changing what is saved for the normal cases: when the visitor leaves 'Bank transfer now', clear the chosen receipt and its tick, and choose the result sentence from the selected option only (the existing sentence 'Our visa team is reviewing your application…' for 'decide with our team'). If the owner would rather keep a receipt that was attached, that is a change to what the record holds and needs the owner's decision and a staging test first. Re-run v4.cjs: the result text must match what the record holds in all three options.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** No customer is told a receipt was received when it was not.
- **10. Expected technical or SEO benefit:** Result text is derived from the same state the save step uses.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the QC skeptic on the local copy. Small today because the 19 application pages have no link to them (M-018); fix it before they are linked. The safe remedy only makes the screen agree with what is saved. Keeping the receipt instead would change the saved record and is the owner's decision.
- **Source:** AQC-91

### M-187 — Headlines follow two styles: 102 of 167 page headings end in a full stop and 65 do not; 'Canada visa.' and 'Canada Visa' are both live

- **1. Issue:** Headlines follow two styles: 102 of 167 page headings end in a full stop and 65 do not; 'Canada visa.' and 'Canada Visa' are both live
- **2. Affected page or component:** Main headings (h1) and section headings (h2) site-wide. With a full stop and lower case: the 21 /visas pages, the 21 /destinations pages, 13 /umrah-packages pages, the 9 /services pages, 7 /package pages, the 3 /book pages. Without a stop and in capitals: the 26 guides, the 19 /apply-visa pages, 8 /umrah-packages pages, the 4 /info pages, the home page
- **3. Responsible specialist:** Creative Director & Visual Design (Agent 04)
- **4. Actual evidence:** Read by the checker from the rendered h1 of all 167 real pages on the local copy (script v3.cjs, 3 Dec 2026): 102 end with a full stop, 65 do not. By capitalisation, 63 are written with a capital on every main word and 42 in ordinary sentence style; the rest mix the two ('Hajj Packages Pakistan - scheme & registration.'). The same visa has both: /visas/canada reads 'Canada visa.' and /apply-visa/canada reads 'Canada Visa'. On the home page the main heading has capitals and no stop while eight of the section headings under it are short sentences with a stop ('International tours.', 'More than Umrah.') and one is not ('Start your enquiry'). The guide pages do the reverse: three plain section headings, then 'Ask our travel assistant.' This is about how headings are written and set, not what they say; the wording itself is covered in A08-13.
  - `site:visas/canada/index.html:136` — "<h1 style="margin-top:14px">Canada visa.</h1>"
  - `site:apply-visa/canada/index.html:127` — "<h1 style="margin-top:14px" id="avName">Canada Visa</h1>"
- **5. Current condition:** Two heading voices are mixed: a short, confident sentence with a full stop ('Umrah packages, all-in.') and a capitalised label with none ('15-Day Umrah Package from Pakistan'). Which one a page gets depends on when it was built, not on what kind of page it is.
- **6. Why it is a problem:** The full-stop headline is the most distinctive piece of typography the site has. Used on some pages and not others it reads as an accident. A visitor who moves from a visa page to its application form sees the same heading change style. Premium brands pick one headline voice and keep it everywhere.
- **7. Recommended solution:** Add a one-line heading rule to the design system (A04-14) and the brand rule sheet (A02-11) and apply it everywhere. Suggested: sentence style, capitals only for names, and either a full stop on every heading or on none - show the owner the home page, a guide and a visa page both ways and let him choose. Change punctuation and capitals only; do not change the words in the same pass (keyword wording is A08-13), and do not touch page titles or descriptions.
- **8. Priority:** Low — Verified problem
- **9. Expected business benefit:** Every page sounds like the same company; the brand's best typographic idea becomes a recognisable signature instead of an inconsistency.
- **10. Expected technical or SEO benefit:** A written heading rule that new pages can follow; no effect on search wording if only punctuation and capitals change.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 added by the skeptic (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Added by the skeptic who re-checked the visual design specialist. An editorial rule, not a fault on any one page; it belongs in the design system's rule sheet and needs the owner's choice of style.
- **Source:** A04-92

## Enhancement priority (15)

### M-145 — Opportunity: keep the visitor's number from the first step of each form and add a one-box 'WhatsApp me back' to follow up drop-offs

- **1. Issue:** Opportunity: keep the visitor's number from the first step of each form and add a one-box 'WhatsApp me back' to follow up drop-offs
- **2. Affected page or component:** /book/*, /apply-visa/*, /plan (step 1 of each); a new one-field form for landing pages
- **3. Responsible specialist:** Conversion Rate Optimization (Agent 15)
- **4. Actual evidence:** From the code and the local tests in this audit: the booking and visa forms collect the WhatsApp number in step 1 but save nothing until the final Submit, after documents and payment (assets/js/mf-booking.js, mf-visa.js). The planner saves only at step 5. A visitor who leaves at the documents or payment step therefore leaves no trace. Apart from these three flows, no form on the site keeps a contact detail (see A15-03 and A15-05).
  - `site:assets/js/mf-booking.js:42` — "customerName (= the phone number — NO name field per owner),"
- **5. Current condition:** Staff only learn about a visitor when a whole form is completed. People who start and stop are invisible.
- **6. Why it is a problem:** People who typed their number and chose a package are the warmest leads the site has. A short WhatsApp message from staff could finish what the form did not.
- **7. Recommended solution:** When step 1 is completed, save a small 'started' enquiry with the number, the package or visa and the page. If the form is later submitted, link the two. Add a one-box 'WhatsApp me the price' form under the banner of landing pages that saves the number with the page name. Say on the form that staff will message the number. The owner decides whether to follow up on unfinished forms.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** Staff can follow up with people who showed clear interest but did not finish.
- **10. Expected technical or SEO benefit:** A measurable step-by-step funnel: started, documents, payment, submitted.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Only after M-002 and M-003. The form must say that staff will message the number; whether to follow up unfinished forms is the owner's choice.
- **Source:** A15-24

### M-146 — Opportunity: new pages customers search for (21-day Umrah, group departure dates, Umrah on instalments), each only if really offered

- **1. Issue:** Opportunity: new pages customers search for (21-day Umrah, group departure dates, Umrah on instalments), each only if really offered
- **2. Affected page or component:** New pages (none exists today)
- **3. Responsible specialist:** On-page SEO & Keyword Strategy (Agent 08)
- **4. Actual evidence:** Gaps found by comparing the keyword map in the report with the searches run on 2 Dec 2026 (US-based search tool; not Google Pakistan). Search volumes are not reliably available — no paid keyword tool or Search Console is connected. 1) 21-day and 28-day Umrah packages: results for "21 days Umrah package Pakistan" were all pages with real 21-day prices (https://www.ilmkidunya.com/umrah-packages/21-days); the site sells 15, 10 and 8 days. 2) Group Umrah departure dates: the city pages say there are monthly group departures but no page lists dates. 3) Umrah on installments outside Ramadan: results for "Umrah on installments Pakistan" were bank schemes and news (https://trips.pk/news/umrah-on-installment). 4) Information pages for the four visas that have only a form: Oman, Sri Lanka, Vietnam, Cambodia. 5) Urdu versions of the five main pages. 6) A dated news post when visa fees or Umrah rules change: results for "Turkey visa for Pakistani fee" were mostly monthly fee-update articles (https://arynews.tv/turkey-single-entry-multiple-entry-visa-fee-in-pakistan-2026), and /news is empty. Related findings by colleagues: A01-17 (season calendar) and A01-18 (tour dates) propose related content.
- **5. Current condition:** The site has no page for several things customers search for and the agency may already sell.
- **6. Why it is a problem:** A page can only win a search if it exists and describes a real offer. These are the gaps closest to money.
- **7. Recommended solution:** In this order, and only where the owner confirms the service and the facts: (1) "21-Day Umrah Package" and, if sold, "28-Day Umrah Package" with real prices; (2) "Group Umrah Departure Dates 2027" — one page listing the actual dates, cities and seats; (3) "Umrah on Installments" as a year-round page if the plan exists outside Ramadan; (4) visa information pages for Oman, Sri Lanka, Vietnam and Cambodia in the same format as the other country pages; (5) Urdu versions of Home, Umrah packages, Ramadan, Umrah visa and Contact, properly translated and marked as Urdu; (6) a short dated news post whenever a fee or rule changes. Not recommended: a page for every city-and-duration pair, or any page whose only purpose is a way of typing a query.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** New enquiries for products the agency can already deliver; a reason for customers and Google to come back.
- **10. Expected technical or SEO benefit:** Fills verified gaps in the keyword map without thin or doorway pages.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Accepted only as a list for the owner to choose from. No page for a service that is not sold, and none until the existing overlaps (M-067, M-022) are resolved.
- **Source:** A08-18

### M-147 — Opportunity: make /travel-agency-in-lahore the real local landing page and link it from the home page, contact page and footer

- **1. Issue:** Opportunity: make /travel-agency-in-lahore the real local landing page and link it from the home page, contact page and footer
- **2. Affected page or component:** /travel-agency-in-lahore, the home page, /contact, the footer
- **3. Responsible specialist:** Local SEO & Google Business (Agent 13)
- **4. Actual evidence:** evidence/inventory.json: /travel-agency-in-lahore has one inbound link, from /umrah-packages/lahore, and none from the menu, footer, home page, /contact or /about (evidence/INVENTORY.md line 131 shows '1 / 0'). The home page title is 'MavensFly — Umrah Packages, Tours & Visas from Pakistan': the word Lahore is not in the title or the main heading. The Lahore page is the only page with a line of directions, the legal-name block and the note about visiting; 48% of its text is unique among the city pages (scratch script uniq2.py).
  - `site:index.html:20` — "<title>MavensFly — Umrah Packages, Tours &amp; Visas from Pakistan</title>"
  - `evidence:INVENTORY.md:131` — "Travel agency in Lahore. | 578 | yes | 1 / 0 |"
- **5. Current condition:** The one page that truthfully answers 'travel agency in Lahore' is hidden: no visitor browsing the site can reach it, and Google sees only one page pointing to it.
- **6. Why it is a problem:** This is the search the business can actually win, because the office is really there. A Lahore page that the site itself treats as unimportant will be treated the same way by Google.
- **7. Recommended solution:** Link the Lahore page from the home page 'Visit us' block, from /contact and from the footer ('Our Lahore office'). Give it the map, directions, landmarks, parking, hours and photos from A13-04 and A13-05, plus 'Read our Google reviews'. Add real route directions from nearby areas only where they are true and useful (for example which road to take from Model Town or Johar Town); do not add a list of neighbourhood names. Consider adding 'Lahore' to the home page title (A08-15). Point the Google profile's website link at the home page for now, with a campaign tag (see A13-92): the home page loads the lead-source script and the Lahore page does not. Switch the profile link to the Lahore page only after that page loads the same script, then keep the choice.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** A strong, findable page for the one city where MavensFLY can win local searches.
- **10. Expected technical or SEO benefit:** Internal links and local content are concentrated on the one true local page.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: visible change, screenshots must be approved first
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The one truthful city page; it should carry the map (M-071) and hours (M-072) once they exist.
- **Source:** A13-16

### M-149 — Opportunity: make the next page open instantly by prefetching links when the visitor touches them

- **1. Issue:** Opportunity: make the next page open instantly by prefetching links when the visitor touches them
- **2. Affected page or component:** All pages (navigation between pages); manifest.json / "Get the app" sheet
- **3. Responsible specialist:** Pre-rendering, SSR & Frontend Performance (Agent 06)
- **4. Actual evidence:** No page has a preload, prefetch or speculation rule (inventory.json preloads: none). LIVE.md: /sw.js and /service-worker.js return 404, yet every page offers "Install the app" with a web manifest (display: standalone). Navigation between pages is a full page load each time; assets are shared, so the cost is mainly the HTML round trip (A06-09).
  - `site:index.html:14` — "<link rel="manifest" href="/manifest.json">"
  - `site:index.html:119` — "<a href="#" data-open-install>Install the app ↓</a>"
- **5. Current condition:** Tapping a link starts the next page from zero. The installed "app" is a home-screen shortcut to the website with nothing stored on the phone.
- **6. Why it is a problem:** Visitors typically open several pages (list, package, booking). On patchy mobile data each step is a fresh wait, and the installed app shows nothing at all without a connection.
- **7. Recommended solution:** Step 1 (small): add one <script type="speculationrules"> block that prefetches same-site links when the visitor touches them (prefetch only, so no analytics or scripts run early). Step 2 (later): a small service worker that keeps the stylesheet, scripts, fonts and logo on the phone and shows a "call or WhatsApp us" page when offline; pages themselves stay network-first so prices are never stale.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** Moving from the list to a package to the booking form feels immediate; the installed app keeps working on a bad connection.
- **10. Expected technical or SEO benefit:** Next-page HTML is already in memory when the tap completes (Chrome, the dominant Android browser); repeat-visit assets served from the device.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The small prefetch step is accepted. The second step, an offline cache for the 'installed app', is not: it adds a way for old content to be shown and nothing in the audit shows a need (M-135).
- **Source:** A06-16

### M-150 — Opportunity, later and only if adverts are run: send 'won' leads back to the advertising platforms

- **1. Issue:** Opportunity, later and only if adverts are run: send 'won' leads back to the advertising platforms
- **2. Affected page or component:** assets/js/mf-attribution.js; the Won status and rupee value on leads in the staff console
- **3. Responsible specialist:** Analytics, Tracking & MarTech (Agent 18)
- **4. Actual evidence:** mf-attribution.js keeps only the value of the first click id it finds (line 94). Local test T2 (scratch folder agents/18, scripts/attr_test.js): ?gbraid=TESTBRAID1 stored clickId 'TESTBRAID1' with nothing to say which kind of id it is; the original stored the name with the value (attribution.dart line 188). Google's help pages (web search, 2 Dec 2026) describe importing offline conversions by click id and 'enhanced conversions for leads', with uploads moved to the Data Manager API from 15 June 2026.
  - `site:assets/js/mf-attribution.js:94` — "if (v) { clickId = v; clickSource = CLICK_IDS[i][1]; break; }"
  - `console:lib/core/marketing/attribution.dart:188` — "clickId = '${e.key}=$v';"
- **5. Current condition:** The staff console knows which leads were won and for how many rupees. The ad platforms never learn it, so they optimise for clicks, not customers. Whether any advert is running is not known.
- **6. Why it is a problem:** A WhatsApp-led business closes sales offline. Telling the platform which clicks became customers is the standard way to make its bidding favour real buyers. It only matters if adverts are run.
- **7. Recommended solution:** Only if adverts are run: keep the click id with its type on every lead and booking; when a lead is marked Won with a value, export or upload it to the ad platform. No campaign or budget change is proposed here.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** Advertising platforms can learn from real sales instead of taps.
- **10. Expected technical or SEO benefit:** The click id is stored in the form the upload tools expect, so the option stays open at no cost.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: Other
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Not for now: nothing is counted yet (M-027) and no advertising is confirmed.
- **Source:** A18-15

### M-151 — Opportunity: the seven tours have prices but no dates, no booking page and no route except a WhatsApp chat

- **1. Issue:** Opportunity: the seven tours have prices but no dates, no booking page and no route except a WhatsApp chat
- **2. Affected page or component:** /tours and the seven /package/<tour> pages (Baku, 4 Countries, Turkey, Dubai, Maldives, Malaysia, Thailand)
- **3. Responsible specialist:** Business Strategy & Model (Agent 01); Technical Architecture & System (Agent 05)
- **4. Actual evidence:** Each tour page's only action is 'Enquire on WhatsApp' (evidence/main_text.json; the Dubai page has four such buttons and one phone link). I searched all seven tour pages and the tours hub: none shows a departure date, none links to the booking form, and the only form is the general 'Enquire' sheet. The booking form already lists all seven tours and has a date-range field for them, but only three booking pages exist (the Umrah ones) and no tour page links to the form. Tours is absent from the header, footer and bottom bar; it is reached from the home page's price table.
  - `site:book/umrah-economy-15/index.html:160` — "Tours only — pick a date range if you have one."
  - `site:package/dubai-tour/index.html:173` — "arranged as custom departures"
- **5. Current condition:** A tour buyer sees a starting price and a WhatsApp button. Nothing is saved, nothing is dated, and there is nothing to book.
- **6. Why it is a problem:** Tours are what the business can sell in the weeks when Umrah entry is closed. Dated group departures — Eid, summer holidays — sell faster than 'tell us your dates' because the customer can say yes to something specific.
- **7. Recommended solution:** Add a 'Request this tour' button that opens the existing booking form with the tour pre-selected and the pay-after-quote option. Publish two or three dated group departures per popular tour, with the price for that date. Add Tours to the menu.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** Tour enquiries become saved, dated requests, and the business gains a product to push between Umrah seasons.
- **10. Expected technical or SEO benefit:** Reuses the booking form that is already built for tours.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 2 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Merged: business and architecture specialists both propose booking pages for the tours. Only after the booking save is fixed (M-002); it also settles M-041.
- **Merged from:** A01-18 (Business Strategy & Model): Seven tours have prices but no dates and no way to book except a WhatsApp chat — and Tours is not in the menu; A05-23 (Technical Architecture & System): Opportunity: online booking pages for the seven tours (the booking form already supports them)

### M-152 — Opportunity: sell to the season calendar: Ramadan now, last Umrah entry 23 March 2027, then tours, then post-Hajj Umrah

- **1. Issue:** Opportunity: sell to the season calendar: Ramadan now, last Umrah entry 23 March 2027, then tours, then post-Hajj Umrah
- **2. Affected page or component:** Home page, /umrah-packages, /ramadan-umrah-packages-2027, /tours, /hajj-packages, the 12 city pages
- **3. Responsible specialist:** Business Strategy & Model (Agent 01)
- **4. Actual evidence:** Public calendar, checked by web search on 2 Dec 2026: Ramadan forecast to start Mon 8 Feb 2027 (68 days away) and Eid al-Fitr 9 or 10 March (UAE Astronomy Centre via Khaleej Times 22 Aug 2026 and The National 9 Sep 2026); Umrah season: visas issued until 9 March 2027, entry until 23 March, exit by 7 April (Saudi Press Agency via Arab News, 17 May 2026); Hajj in mid-May 2027, with the Day of Arafah about 15 May (Khaleej Times, 22 Aug 2026; Wego, updated 11 Aug 2026). All moon-dependent dates can shift by a day. On the site: no page mentions the season's end, and the Lahore page says monthly group departures run but no page gives a single departure date.
  - `site:umrah-packages/lahore/index.html:186` — "We run coordinated monthly group departures from Lahore with an experienced group leader"
  - `site:ramadan-umrah-packages-2027/index.html:137` — "an estimated 8 February to 9 March 2027"
- **5. Current condition:** The site sells the same three Umrah packages all year and treats Ramadan as one section of the home page. Nothing tells a visitor what can be booked for which dates.
- **6. Why it is a problem:** Umrah is the main product and it has a hard stop: after 23 March nobody can enter until the new season opens after Hajj. The weeks between are when tours, visit visas and tickets must carry the business — and when next season's Umrah can be pre-sold.
- **7. Recommended solution:** Run the site to a simple calendar. Now to early February: Ramadan first on the home page and menu, with dated departures and seats left. February to 23 March: 'last Umrah departures of the season'. March to May: Eid and spring tours, visit visas, tickets, plus a list for post-Hajj and summer-holiday Umrah. Publish the group departure dates the Lahore page mentions. Review the calendar on the first of each month.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** The right product is in front of visitors in each selling window, and the ten-week gap in Umrah travel is planned for instead of discovered.
- **10. Expected technical or SEO benefit:** Dated departures can be marked up for search engines as real offers.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** The calendar dates are forecasts from public sources; the owner confirms before any date is published.
- **Source:** A01-17

### M-153 — Opportunity: publish double and triple room prices, priced add-ons, and a route for groups and companies

- **1. Issue:** Opportunity: publish double and triple room prices, priced add-ons, and a route for groups and companies
- **2. Affected page or component:** Umrah package pages, /umrah-packages/family-umrah, /group-tickets, /about
- **3. Responsible specialist:** Business Strategy & Model (Agent 01)
- **4. Actual evidence:** Every Umrah price on the site is per person with four sharing a room. The family page sends families of three, five, six or seven to WhatsApp for a price. Travel insurance appears only under 'Not included … unless arranged', with no price. The About page offers corporate clients a 15-day credit facility, but no page or form exists for companies or for mosque and family groups beyond the group-ticket form (which saves nothing). The owner's compliance notes record that competitors publish double, triple and quad prices — that is the owner's research and I have not re-checked it.
  - `site:package/umrah-economy-15/index.html:164` — "Prices shown are “from” rates per person on a quad-sharing basis."
  - `site:umrah-packages/family-umrah/index.html:149` — "triple-sharing rooms; priced per person on WhatsApp with any family discount applied."
- **5. Current condition:** The site shows the lowest possible price for each package and leaves every upgrade to a WhatsApp conversation.
- **6. Why it is a problem:** Couples and small families do not travel four to a room. Showing only the quad price makes the real quote feel like a price rise, and hides the upgrades on which an agency usually earns more.
- **7. Recommended solution:** Show a three-row price ladder (quad, triple, double) on each package. Offer priced extras at booking: insurance, private transfers, hotel upgrade, SIM. Add one page with a saved form for groups of ten or more and for companies. Owner supplies the prices.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** Higher average booking value and fewer 'the price went up' conversations.
- **10. Expected technical or SEO benefit:** Room-basis prices can be published as separate offers in structured data.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Prices are the owner's to supply; none may be invented. Overlaps with the room-type prices asked for in M-036.
- **Source:** A01-19

### M-154 — Opportunity: publish dated group departures with seats left; two rivals do

- **1. Issue:** Opportunity: publish dated group departures with seats left; two rivals do
- **2. Affected page or component:** /umrah-packages, /umrah-packages/lahore, package pages
- **3. Responsible specialist:** Competitor & Market Intelligence (Agent 19)
- **4. Actual evidence:** MavensFLY's Lahore page says it runs coordinated monthly group departures with a group leader, but no page gives a date. On 2 Dec 2026 Hisar Travel listed departures on 31 Dec 2026, 6 Jan 2027 and 15 Mar 2027, each with nights per city, both hotels and a price, and marked its cheapest 31 December tier 'Sold out'; D'Travel showed a departure date (9 or 10 Dec 2026) on each of its 20-plus package cards. The other seven rival Umrah sellers showed no dates. Whether MavensFLY's monthly groups really run is the owner's to confirm (A13-12 raises the same doubt for other cities). Correction from the independent re-check: Replace 'D'Travel showed a departure date (9 or 10 Dec 2026) on each of its 20-plus package cards.' with 'D'Travel printed the same listed departure (9 or 10 Dec 2026) on every package card for every city, length and tier, which looks like a next-available date rather than a group schedule.' Add: 'Neither rival shows a number of seats left; Hisar shows a status per tier (Available or Sold out).'
  - `site:umrah-packages/lahore/index.html:186` — "We run coordinated monthly group departures from Lahore with an experienced group leader"
- **5. Current condition:** The site says groups leave every month and gives the customer no date to book.
- **6. Why it is a problem:** A date turns 'enquire' into 'reserve'. It also gives honest urgency: a real 'Sold out' on one date sells the next one without any pressure wording.
- **7. Recommended solution:** If the groups are real (question 13), list the next three departures on /umrah-packages and the Lahore page: date, days, nights per city, tier, price and seats left, updated by hand each week. If they are not, remove the sentence. Do not publish a date the business has not actually booked. Correction from the independent re-check: Replace 'tier, price and seats left, updated by hand each week' with 'tier, price and an honest status (Available, Few left or Full) that a named member of staff updates every week; show a seat number only if it is the real number that day'.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** A concrete thing to book, and a reason to act this week rather than 'sometime'.
- **10. Expected technical or SEO benefit:** Dated offers can be added to the existing package data and give Google fresh, specific content.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Only if the groups are real; if they are not, the sentence that says groups leave every month should go (M-056).
- **Source:** A19-11

### M-155 — Opportunity: offer five key pages in Urdu; one rival has a full Urdu site

- **1. Issue:** Opportunity: offer five key pages in Urdu; one rival has a full Urdu site
- **2. Affected page or component:** /umrah-packages, /package/umrah-economy-15, /ramadan-umrah-packages-2027, /umrah-cost-from-pakistan, /contact
- **3. Responsible specialist:** Competitor & Market Intelligence (Agent 19); UI/UX (Agent 03)
- **4. Actual evidence:** Of the 10 rivals read on 2 Dec 2026, one (Muhammad Travels) links an Urdu version from every page (its /ur/ home page loaded, HTTP 200) and one (Babaaz) displays customer reviews written in Roman Urdu; the other eight are English only. MavensFLY is English (html lang="en") with a Roman Urdu paragraph on the cost page and on a few others. Demand for Urdu pages was not measured; it would need Search Console or a keyword tool. Correction from the independent re-check: Replace 'one (Muhammad Travels) links an Urdu version from every page (its /ur/ home page loaded, HTTP 200)' with 'one (Muhammad Travels) links an Urdu version from each of the three pages read; its /ur/ home page loaded (HTTP 200, right-to-left, about 420 words of Urdu) and links to an Urdu listing, guides page and six package pages - shorter than its English site'. Replace 'on the cost page and on a few others' with 'on the cost page and the FAQ page'.
  - `site:umrah-cost-from-pakistan/index.html:156` — "Rates confirm kar ke bataye jate hain — WhatsApp par apni dates aur sheher bhej dein."
- **5. Current condition:** A parent or grandparent who reads Urdu more easily than English has one rival site in this survey that speaks to them directly.
- **6. Why it is a problem:** Umrah is often decided by older family members. An Urdu page is rare among the agencies compared, so it is a cheap way to be different, and it fits the 'first Umrah, fully guided' position (option 5).
- **7. Recommended solution:** Start with five pages in Urdu script, written by a native speaker and not machine-translated, each linked from its English twin. Decide after a month from enquiries whether to extend. Owner decides (question 17).
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** Reaches the family decision-maker that nine of ten rivals do not address.
- **10. Expected technical or SEO benefit:** Urdu pages need the correct language and right-to-left markup and a language link between the two versions; the site has neither today.
- **11. Estimated effort:** Large (2 to 5 days); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections; 1 confirmed (of 2 specialist findings merged here)
- **Chief Auditor's ruling:** Two specialists propose the same five-page trial. Written by a native speaker, not machine-translated, and kept only if enquiries justify it.
- **Merged from:** A19-12 (Competitor & Market Intelligence): Offer five key pages in Urdu: one rival has an Urdu version of its main pages, MavensFLY has one Roman Urdu paragraph; A03-30 (UI/UX): Opportunity: offer the key journey in Urdu (home, Umrah packages, one package page, booking form, contact)

### M-156 — Opportunity: sell Umrah with a Turkey or Dubai stopover; rivals with the same product mix already package it

- **1. Issue:** Opportunity: sell Umrah with a Turkey or Dubai stopover; rivals with the same product mix already package it
- **2. Affected page or component:** New combined package pages; links between /umrah-packages and /tours
- **3. Responsible specialist:** Competitor & Market Intelligence (Agent 19)
- **4. Actual evidence:** On 2 Dec 2026 Travels Scope's Umrah page listed 'Umrah via Turkey' and 'Umrah via Dubai' alongside its packages by length, and Trips.pk's Umrah search form offered an 'Umrah + combo' package type. MavensFLY already sells a Turkey tour, a Dubai tour and three Umrah tiers as separate products (/package/turkey-tour, /package/dubai-tour) and holds visa pages for both countries, but no page combines them. The three Umrah-only rivals (Muhammad Travels, Hisar, Basma) cannot offer this. Demand was not measured.
- **5. Current condition:** Each product is sold alone. A family wanting Umrah and a few days in Istanbul or Dubai has to ask for it.
- **6. Why it is a problem:** It uses breadth, the one thing the Umrah specialists lack, and raises the value of a booking without a new supplier.
- **7. Recommended solution:** If the owner can price it reliably, publish one 'Umrah + Istanbul' and one 'Umrah + Dubai' page with the route, nights, visas needed and a 'from' price, linked from /umrah-packages and the two tour pages. Only if the service is really offered.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** A higher-value product that Umrah-only rivals cannot match.
- **10. Expected technical or SEO benefit:** Creates the links between the Umrah, tour and visa sections that the site lacks today (A01-06).
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: a business decision
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Only if the service is really offered and can be priced reliably.
- **Source:** A19-13

### M-157 — Opportunity: a 'how to check an Umrah agent before you pay' guide, answered with MavensFLY's own details

- **1. Issue:** Opportunity: a 'how to check an Umrah agent before you pay' guide, answered with MavensFLY's own details
- **2. Affected page or component:** New guide under /guides, linked from /umrah-packages and /about
- **3. Responsible specialist:** Competitor & Market Intelligence (Agent 19)
- **4. Actual evidence:** Four sites that appeared in the 2 Dec 2026 searches publish this checklist: Wego's Umrah guide (check the agent against the government list on the day you pay), ilmkidunya's Lahore page ('How to Choose an Umrah Travel Agent in Lahore'), Trips.pk's Umrah page (check the hotel on a map before confirming) and Basma's guides on choosing an Umrah agency in Lahore and on what to check in a quotation before paying. None of MavensFLY's 26 guides (/guides) covers it. The page is only credible if MavensFLY answers its own checklist, so it depends on A19-01 (hotel and room in writing), A19-02 (reviews) and A19-06 (licence number).
- **5. Current condition:** Customers learn how to judge an agent from MavensFLY's rivals and from content sites, then apply that checklist to MavensFLY's pages, which do not yet answer it.
- **6. Why it is a problem:** It is the question behind every Umrah enquiry, it fits the site's honest tone, and it puts positioning option 1 into one page a customer can share with family.
- **7. Recommended solution:** Write one guide: the six or seven checks a family should make (licence and where to verify it, hotel names and distance in writing, room sharing, what is excluded, company-name bank account, receipt, refund terms), each followed by MavensFLY's own answer. Publish only after the answers exist. Describe; do not copy any rival's wording.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** Positions MavensFLY as the agency that invites checking, which most rivals do not.
- **10. Expected technical or SEO benefit:** A natural home for links to the package pages, /track, /reviews and the payment page.
- **11. Estimated effort:** Small (under 2 hours); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Publish only after the registration details exist to answer it (M-013).
- **Source:** A19-14

### M-178 — Opportunity: answer this season's questions on existing pages: when the Umrah season ends, vaccination proof, 'can I still book Ramadan?'

- **1. Issue:** Opportunity: answer this season's questions on existing pages: when the Umrah season ends, vaccination proof, 'can I still book Ramadan?'
- **2. Affected page or component:** New answer blocks on /umrah-visa-assistance, /ramadan-umrah-packages-2027, /guides/umrah-health-and-vaccinations, /guides/umrah-for-women, /visas/uae; Roman Urdu versions on /umrah-cost-from-pakistan and /faqs
- **3. Responsible specialist:** Answer Engine Optimization (Agent 09)
- **4. Actual evidence:** Nine web searches on 3 Dec 2026 with a US-based search tool (not Google Pakistan, no 'People also ask' data, no search volumes). Question phrasings taken from the titles of pages returned: 'How Much Money Is Required for Umrah from Pakistan?' (trips.pk), 'can i book ramadan umrah packages 2027 now' (trips.pk), 'Umrah During Ramadan 2027: Dates, Packages, Rules & What to Watch Out For' (Wego), 'Final Date Announced for Umrah Visas and Pilgrims Departure' (ProPakistani), 'When Does Umrah Start After Hajj? 2026-27 Season Dates' (trips.pk), 'Umrah Without Mahram: A Complete Guide for Women Travelling Solo in 2026' (Wego), 'NADRA vaccination certificate made mandatory for Hajj, Umrah pilgrims' (Express Tribune), 'Dubai Visa Price in Pakistan' (Apricot Tours), 'dubai visa processing time' (Wego), 'Turkey Visit Visa from Pakistan - Fee & Requirements' (trips.pk). Mapped against evidence/main_text.json: no page answers when the Umrah season ends or the last date to travel; no page mentions the vaccination certificate format; the Ramadan page tells readers to book in 'October to December 2026' and does not say whether booking is still possible in December; the mahram question is not answered (A09-02); the UAE page says 'Dubai' in its title but in no visible heading or question. The full question map is in the report.
- **5. Current condition:** The site covers cost, visa time, visa fee and Ramadan prices well. It is silent on several questions that news sites and the largest rival answer in their page titles.
- **6. Why it is a problem:** Each unanswered question is a search where MavensFLY cannot appear and a WhatsApp chat that starts with a rival's answer. Roman Urdu matters because that is how many customers type and speak; the site already has one such answer and it reads naturally.
- **7. Recommended solution:** Once the owner confirms the facts (A09-08), add these as answer blocks on existing pages, not new pages: 'When does the Umrah season end in 2027?', 'What vaccination proof do I need for Umrah from Pakistan?', 'Can I still book Ramadan 2027 Umrah?', 'Can a woman go for Umrah without a mahram?', 'How much is a Dubai visa from Pakistan and how long does it take?'. Add Roman Urdu versions of the five most asked questions beside 'Umrah ka kharcha kitna hai?' (Umrah visa kitne din mein lagta hai, Umrah visa ki fees, Ramadan Umrah package price). Colleague A19-12 proposes full Urdu pages; this is the smaller first step. Confirm real demand in Search Console before writing more.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** More of the questions that lead to a booking are answered by MavensFLY first, in the language customers use.
- **10. Expected technical or SEO benefit:** Five to ten new question-and-answer passages on pages that already rank or are indexed, with no new thin pages.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 not yet re-checked (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Accepted only after the Umrah rules are confirmed (M-159): each of these answers is a rule or a date the owner must stand behind. Answer blocks on existing pages, not new pages. The question list comes from page titles found with a US-based search tool, not from search volumes. Roman Urdu versions of five questions are the light alternative to M-155.
- **Source:** A09-11

### M-179 — Opportunity: make the cost page one dated 'Umrah from Pakistan: key facts' page built from the company's own prices and official sources

- **1. Issue:** Opportunity: make the cost page one dated 'Umrah from Pakistan: key facts' page built from the company's own prices and official sources
- **2. Affected page or component:** New page; draws on /umrah-cost-from-pakistan, /hajj-packages, /visas/saudi-arabia-umrah and the 12 /umrah-packages/<city> pages
- **3. Responsible specialist:** Generative Engine Optimization (Agent 10)
- **4. Actual evidence:** The raw material is already on the site but scattered and undated. Own prices: Economy 15 days from PKR 285,000, Executive 10 days from 425,000, VIP 8 days from 695,000 (home page); Economy by departure city in the 12 city tables (285,000 from Lahore, 295,000 from Multan and Peshawar, 298,000 from Faisalabad); Umrah visa fees for 14, 30 and 90 days (PKR 32,000, 38,000, 55,000 on /visas/saudi-arabia-umrah); transfer prices by vehicle on /transport; hotel price bands by distance on /hotels. Official figures: the Hajj page already gives Pakistan's 179,210 places, the 60:40 split and the scheme prices with dates. The cost page has two captioned tables but describes them as 'indicative PKR figures already published on this site', with no date. Rival pages that led a colleague's searches publish a dated price section (A08-17). I did not measure demand for such a page; no keyword tool is connected.
  - `site:umrah-cost-from-pakistan/index.html:147` — "<caption>Umrah packages — indicative per-person prices</caption>"
- **5. Current condition:** The site holds first-hand price data that few others publish by departure city, but no single page presents it as dated facts.
- **6. Why it is a problem:** Assistants cite pages that give a number, a date and a source in one place. A small agency cannot out-publish the large portals, but it can be the page that says, each month, what an Umrah from Lahore actually costs, from its own price sheet.
- **7. Recommended solution:** Turn /umrah-cost-from-pakistan into the reference page (or add /umrah-facts and link the two). Sections, each a small table with a 'checked on' date: (1) what an Umrah costs this month by package and by departure city, from MavensFLY's own price sheet, with last month's figure beside it once there is a history; (2) what moves the price: hotel distance bands, season, room sharing; (3) visa: durations, fees, documents, with the official source; (4) vaccinations, with the official source; (5) season calendar: Ramadan dates, last Umrah entry before Hajj (A01-17); (6) Hajj quota and scheme prices, linked to the Ministry. One sentence above each table that states the answer in words. A line at the top: 'Figures are MavensFLY's own prices unless a source is named. Checked on <date> by <name>.' Update it on the first working day of each month and keep the old figures, so the page becomes a price record. Never fill a gap with an estimate.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** A page other people and AI answers have a reason to quote and link to, which also answers the customer's first question: how much, from my city, this month.
- **10. Expected technical or SEO benefit:** One canonical, dated data page for price and rule facts, replacing copies of the same table on seven or more pages.
- **11. Estimated effort:** Medium (half a day to a day); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Accepted as a development of the existing cost page, not as a new address competing with it (M-067). It depends on dated prices (M-161) and sourced rules (M-162); demand for such a page was not measured. A 'last month' comparison column is not accepted until there is a real history to print.
- **Source:** A10-10

### M-180 — Opportunity: an eight-week writing plan to Ramadan: facts first, then Ramadan pages, packages, FAQ, visas, guides and About

- **1. Issue:** Opportunity: an eight-week writing plan to Ramadan: facts first, then Ramadan pages, packages, FAQ, visas, guides and About
- **2. Affected page or component:** /, /ramadan-umrah-packages-2027, /ramadan-offer, /umrah-packages, 3 Umrah package pages, /umrah-cost-from-pakistan, /faqs, /visas, 8 guides, /about, /info/refund-policy, /hajj-packages
- **3. Responsible specialist:** Content Strategy & Copywriting (Agent 14)
- **4. Actual evidence:** Season dates, web search on 3 December 2026 (query: 'Ramadan 2027 expected start date 1448 AH and Hajj 2027 Day of Arafah expected date'): Khaleej Times, 22 August 2026, citing the UAE's Astronomy Centre, https://www.khaleejtimes.com/uae/ramadan-eid-al-fitr-eid-al-adha-2027-likely-dates gives Ramadan from 8 February 2027, Eid al-Fitr 9 or 10 March, Day of Arafah 15 or 16 May, Eid al-Adha 16 or 17 May 2027. All are forecasts until the moon is sighted. The site's own Ramadan dates (about 8 February to 9 March 2027) agree with this. Eight weeks from today ends on 28 January 2027, eleven days before Ramadan. Search volumes were not measured: no keyword tool or Search Console is connected, so the search needs below are stated as needs, not as numbers.
  - `site:ramadan-umrah-packages-2027/index.html:89` — "Ramadan 1448 AH is expected to run from about 8 February to 9 March 2027"
- **5. Current condition:** There is no publishing plan. The Ramadan pages were written for a booking window that is now closing, and the highest-value pages still carry the problems listed in this report.
- **6. Why it is a problem:** Ramadan is expected to start on about 8 February 2027, so these are the last eight weeks in which a Ramadan page can still help a late buyer; how many people book this late is not measured, and the site itself advises booking three to five months ahead. The order of work should follow the money: correct facts, then the pages buyers land on, then the pages that bring new readers.
- **7. Recommended solution:** Week 1 (3–9 Dec): facts. Owner signs the price ledger; fix the UK fee; add 'Prices checked on'; new home opening. Week 2 (10–16 Dec): /ramadan-umrah-packages-2027 and /ramadan-offer for the need 'Ramadan Umrah 2027 price from Pakistan': days, hotel class and room basis for each range, last date to book, instalment terms. Week 3 (17–23 Dec): /umrah-packages opening and the three package summaries for 'Umrah package price, what is included'. Week 4 (24–30 Dec): remove '2026' from 25 headings and questions; refresh /umrah-cost-from-pakistan for 'Umrah cost from Pakistan' (English and Roman Urdu). Week 5 (31 Dec–6 Jan): rewrite the 23 FAQ answers; refund page as a table once the owner supplies the numbers. Week 6 (7–13 Jan): /visas opening with fees, and cards for Oman, Sri Lanka, Vietnam and Cambodia if offered, for 'Dubai visa price', '<country> visa from Pakistan'. Week 7 (14–20 Jan): deepen four guides: Umrah in Ramadan, visa requirements, health and vaccinations, Umrah for women. Week 8 (21–27 Jan): About page; four more guides; a dated 'last places for Ramadan' note on the Ramadan page; rewrite the Hajj page for people who missed the 30 November deadline. After Ramadan: Shawwal Umrah and summer tours, then Hajj. The Day of Arafah is expected on 15 or 16 May 2027.
- **8. Priority:** Enhancement — Opportunity
- **9. Expected business benefit:** The team's limited writing time goes to the pages that decide Ramadan bookings, in the weeks when those bookings are made.
- **10. Expected technical or SEO benefit:** Each week's work is a small, reviewable batch of pages on existing addresses; no new page is needed until week 6.
- **11. Estimated effort:** Very large (over a week); fix lives in: MavensflyHTML
- **12. Approval required:** Yes: wording, prices, claims or new pages
- **State:** Not started
- **Independent re-check:** 1 confirmed with corrections (of 1 specialist finding merged here)
- **Chief Auditor's ruling:** Taken as the content specialist's proposed order of work, not as a separate commitment: each week's work is already a finding in this report, and the Chief Auditor's roadmap sets the real order. The principle is accepted: correct the facts before writing anything new. Ramadan dates are forecasts until the moon is sighted, and search demand was not measured.
- **Source:** A14-14

## What each of the 20 specialists found

### Agent 01 — Business Strategy & Model

MavensFLY has a clear offer and honest pricing for Umrah, visas and tours, and a capable staff console behind it, but the new website loses buyers between the offer and the office. One form (the Umrah visa application linked from every page) accepts a passport and a payment receipt and saves nothing; most other enquiry routes leave no record; and no visitor statistics are being collected. With Ramadan forecast to start on 8 February 2027 — 68 days away — the first jobs are to stop those leaks, fix the Ramadan instalment offer, and put flights, hotels, transport, tours, the planner and the policies where a visitor can find them. After that the gains are in opening the visa pages that already hold prices, showing checkable proof, and running the site to the season calendar.

Reported 20 issues. Skeptic: 12 confirmed, 6 corrected, 2 relabelled, 0 refuted, 1 added. Full report: `docs/enterprise-audit/agents/01-business-strategy.md`.

Skeptic's view of this report: This is a reliable report. Every count I re-ran reproduced (148 pages with no saving script, 79 of 167 pages reachable from the home page, 40 visa cards, 204 copies of one price in 45 files, the empty Tag Manager container, the Umrah visa form that saves nothing), the calendar dates match public reports, and I found no invented figure, no claim about what Google has indexed and no licence or review stated as fact. Nothing was refuted. The corrections are overstatements and fix details rather than wrong facts: the Umrah visa payment step does carry an optional WhatsApp button, 678 (not 875) WhatsApp links open an empty chat, and 'no visitor data' should read 'nothing reaches Google'. The main things to fix are in the remedies: do not raise the 600 KB upload limit (files are stored inside database records), do not put the empty reviews page and the placeholder policies in the menu before they are mended, mend the lead source record before loading it on every page, and treat wiring the Umrah visa form to the database and the visible 'prices checked on' line as owner-approved changes rather than silent technical ones; the 2026-in-titles item is a job to do before 1 January, not a fault that exists today.

Working well, keep it:
- Prices are published for every main product and the basis is stated — more open than 'call for price'. (evidence/main_text.json: /umrah-packages 'From PKR 285,000'; package pages 'Prices shown are “from” rates per person on a quad-sharing basis'; seven tours with prices; three Ramadan price bands; Umrah)
- The site refuses to over-promise, which suits a market where buyers fear being cheated. Keep this tone. (package/umrah-vip-7/index.html line 160 'No hotel name is promised on this page.'; hajj-packages/index.html line 135 'Explainer only — no Hajj packages sold here'; 'Representative photo' captions on 9)
- WhatsApp-first buying matches how customers actually buy, and product buttons arrive with the product and price already written. (evidence/inventory.json: 166 different pre-written WhatsApp messages, e.g. the Ramadan page's 'I am interested in the Last Ashra Ramadan 2027 Umrah package (PKR 750,000–1,200,000+)'.)
- The trip planner is a well-made five-step lead form, and it is the one enquiry form that saves to the console with a source. (assets/js/mf-plan.js writes an enquiry with source 'trip-planner', market (Pakistan or overseas) and all answers; I completed it on the local copy.)
- The apply-visa pages use the right model: send the request first, pay after the quote. (Local run of /apply-visa/uae: the option 'Decide with our team (recommended)' is selected by default; assets/js/mf-visa.js saves the application and documents.)
- A real back office already exists — leads with source and campaign, bookings, invoices, supplier quotes, staff alerts and a customer tracker. (lib/features/admin/ (admin_leads.dart, admin_booking_crm.dart, marketing_perf.dart, booking_reports.dart, admin_invoices.dart); docs/NOTIFICATIONS.md ('lead.new' goes to staff by WhatsApp); server/tri)
- A Ramadan 2027 page is live with three price bands, and its dates match public forecasts. (ramadan-umrah-packages-2027/index.html line 137 'an estimated 8 February to 9 March 2027'; Khaleej Times (22 Aug 2026) and The National (9 Sep 2026) report a forecast start of 8 February 2027.)
- The Hajj page is honest that no Hajj packages are sold, and its quota figures match press reports. (hajj-packages/index.html: 179,210 places, 107,526 government, 71,684 private — the same figures as Arab News, 4 Sep 2026.)

Could not check: Real numbers — enquiries, bookings, revenue, margins, refunds, reply times: no access to the console's data, bank statements or the WhatsApp inbox, and the site shows no margins; Google Analytics, Tag Manager, Search Console, Business Profile and Ads accounts: none is connected, so I read only the public container file; Whether the three paths that do save on the live site (trip planner, booking form, apply-visa pages) arrive correctly in the console and alert staff: testing would create real records, so I read the c; Licences, registrations, years in business, customer counts and review scores: these are claims on the website and were not verified; Competitor prices, market size and search volumes: another specialist's lane, and no paid keyword tool is available; Whether the Hajj private-scheme deadline was extended to 30 November 2026: press reports say 20 November and I did not confirm with the Ministry

### Agent 02 — Branding & Corporate Identity

MavensFLY looks like one company: the same navy and blue, the same two typefaces and the same phone number on every page, and a plain, honest way of speaking on most of them. It does not yet read like one company. The name is spelled three ways on the first screen, the tagline is hidden, and the quotation a customer receives from the office shows different phone numbers, a Gmail address and payment methods the website never mentions. The trust line 'Government Registered' is repeated 360 times with nothing a customer can check, beside a legal name that differs from the bank account titles. The fix is mostly a set of decisions by the owner, written on one page, then applied everywhere.

Reported 12 issues. Skeptic: 1 confirmed, 9 corrected, 2 relabelled, 0 refuted, 1 added. Full report: `docs/enterprise-audit/agents/02-brand-identity.md`.

Skeptic's view of this report: The report is careful with facts: every count I re-ran on the site and every cited console line matched, apart from a few small totals, and it states no licence, review count or search ranking as fact. Its weak point is treating screenshots and source text as the screen: the 'unreadable' logo line is an effect of a low-resolution screenshot and is readable at real phone resolution, the home label is shown in capitals, and the job-board 'advert with a salary' is a closed vacancy with no salary on the profile. Five items carried more weight than their evidence (A02-04, A02-06, A02-08, A02-09, A02-10), and two proposed fixes would make things worse: ice blue for small text falls below readable contrast, and moving the 'representative photo' notes takes them away from the photos they qualify. The two High findings stand and should lead (A02-01 quotations with different numbers, a Gmail address and other payment methods; A02-02 'Government Registered' beside a legal name that differs from the bank titles), and I added the unbacked 'operator filing on Nusuk' claim on 20 pages (A02-91).

Working well, keep it:
- One colour scheme and two typefaces, exactly the stated brand, on every page and in the staff console. Keep it. (site.css lines 5-9 define navy #102748, blue #004577 and ice blue #0E7BDA; SWEEP.md 'Design language' lists the same three as the colours rendered and Nunito (615,709 characters) and Montserrat (36,93)
- One phone number, written one way, everywhere on the website. (1,098 WhatsApp links and 388 call links all use +92 325 7359610; no second number appears on the site.)
- The share image is well made and on-brand. (og-image.png, 1200 x 630: white logo on navy, the trust line, three services, phone and web address; referenced by all 167 real pages.)
- A plain, honest voice that refuses to over-promise. This is the brand's best asset. ('Talk to a person, not a form.' (contact/index.html line 130); 'No honest agency can guarantee a visa' (/travel-assistant); 'if a page ever asks for card details, it is not us' (/contact); 'We never c)
- Respectful, consistent wording for the holy places and for money. ('Makkah' 221 times and 'Madinah' 242 times, never 'Mecca' or 'Medina'; 'PKR' 893 times, never 'Rs'; 'WhatsApp' 788 times with no misspelling (evidence/main_text.json).)
- The logo's description for screen readers is identical on every page. (alt text 'MavensFLY Travel & Tours' 355 times on 168 pages, no variant.)
- A real office photograph with the company's banner in it, and a named founder. These are proof no stock photo can give. (assets/office.jpg on 10 pages (about--mobile-s04.jpg); founder named on about/index.html line 164.)
- The logo drawing itself is clean and distinctive at large sizes and should not be redrawn. (og-image.png and the 1200 px white logo; the problems in A02-04 are about sizes and file versions, not the design.)

Could not check: The live Facebook, Instagram and TikTok profiles: all three refused an anonymous visit (login wall, 'too many requests', empty page). Their names, pictures, bios and activity are not measured. The own; The Google Business Profile and what Google shows in Pakistan for the brand name: no account is connected and my search tool searches from the United States.; The WhatsApp Business profile (display name, picture, description, verified tick): it can only be seen from a phone.; PDFs as printed: I read the code that builds quotations, vouchers and invoices but did not generate one, because that needs a login to the staff console.; Printed material and the office signboard, apart from what the one office photograph shows.; Whether the name or logo is registered as a trade mark: not checked; it needs a search at the Intellectual Property Organisation of Pakistan.

### Agent 03 — UI/UX

The site looks consistent and calm, prices are shown openly, buttons are large and text is readable; the weak point is not the look but what happens when a visitor tries to act. The Umrah visa form that every footer links to tells the customer 'your application is with our team' while saving and sending nothing, and the booking and visa forms show 'received' before anything is saved. The menus reach only 7 of 167 pages, so Hajj, flights, hotels, the policies, 19 visa fee pages and 19 visa application forms cannot be found by browsing. Developer notes ('Live URL', 'placeholder wording', 'Preview') are printed on customer pages, and several forms either hide their error messages or show them before any mistake.

Reported 30 issues. Skeptic: 18 confirmed, 8 corrected, 4 relabelled, 0 refuted, 1 added. Full report: `docs/enterprise-audit/agents/03-ui-ux.md`.

Skeptic's view of this report: This is a reliable report: I re-ran the specialist's tests on the local copy and every measured figure I checked reproduced, often to the pixel (the Umrah visa form that saves nothing, 'received' shown before the save, the 79-of-168 reach count, the 40 visa cards, the overflow widths, the StatCounter shares), and no invented figure, credential or claim about Google was found. Nothing was refuted; the corrections are overstatements in wording rather than wrong facts: the booking form does not strictly 'demand' documents and a receipt (both have a skip route), the home form's result is hidden only in some screen positions, and first screens are not without any way to act. The main thing to fix is one item under 'what is working': the bottom-bar Enquire panel is praised as showing its result, but on screens shorter than about 780 px its WhatsApp button opens below the screen (my test at 640 and 667 px; reported as A16-01), and all phone tests used the full screen size as the browser window, so first-screen findings are slightly understated. Three approvals were tightened (visa hub is an owner decision, the upload fix adds visible wording, the Back-button change is visible), one severity lowered (error messages, High to Medium), and two fixes need care not to disturb saved data: keep the 600 KB cap and the stored phone format, and check Track with an existing reference instead of creating and deleting a live booking.

Working well, keep it:
- One clear headline on every page, visible on the first phone screen; no sideways scrolling and no layout jumping when any page loads (evidence/SWEEP.md: 'H1 in first screen: yes' and 'Layout shift 0' on all 168 pages; 'Horizontal overflow at mobile width (0 pages)')
- Readable text: every text colour on a plain background passes the contrast standard (scratchpad/agents/03/t09_contrast.cjs: 189 text/background pairs across 9 templates, lowest 4.91:1 (standard asks 4.5:1); axe found no contrast failures (evidence/SWEEP.md))
- Large, thumb-friendly main buttons and bottom bar (site.css line 40 '.btn{…min-height:48px'; bottom-bar buttons measured 75×56 px, menu rows 57 px tall (logs/t01_nav.log))
- Prices are shown openly with 'from · per person', and photos that are not MavensFLY's own are labelled as representative (Package cards and package pages (e.g. package/umrah-economy-15/index.html line 146 'Starting price'); 'Representative photo — not a MavensFLY group.' on tour cards (main.js line 186))
- WhatsApp buttons inside page content arrive with a ready-written message naming the package, visa or city (Rendered crawl: 249 WhatsApp links in page content carry a prepared message (scratchpad/agents/03/crawl.json))
- The bottom bar keeps an 'Enquire' button on every phone screen, and its panel works: result visible, closes with the Close button, the backdrop or Escape (logs/t01_nav.log: panel opens at y=300, result shown at y=582–804 on an 844 px screen, closes on backdrop tap and Escape)
- The Track page handles every outcome in plain words and always offers WhatsApp: 'Checking…', not found, service unavailable, too many tries, cancelled (logs/t07_forms.log with pretend service answers; messages defined in mf-track.js lines 73–75)
- The visa application form's payment step is the right pattern: 'Decide with our team (recommended)' is the default, so nobody must pay before a price is confirmed (apply-visa/uae/index.html line 190; logs/t05_submit2.log)

Could not check: Nothing was clicked or submitted on the live site (forbidden); live behaviour of forms is inferred from identical files plus local reproduction; What actually arrives in WhatsApp on a real phone: WhatsApp was never opened, only the link and message were read; Whether a real booking reference is found on the live Track page (needs a real test booking by the owner; see A03-28); Real devices: iPhone Safari, Samsung Internet and in-app browsers (Facebook, Instagram, TikTok) were not tested; all runs used Chromium phone emulation; Screen readers (TalkBack, VoiceOver) were not run; accessibility findings come from code, keyboard tests and the automated axe run; Where visitors really drop off: no Google Analytics, Microsoft Clarity or Search Console access, so journey friction is judged from testing, not from visitor data

### Agent 04 — Creative Director & Visual Design

The site already looks like one brand: navy and blue, two good typefaces, clean cards, no sideways scrolling, honest photo captions. It does not yet look like a premium travel brand, for three reasons. First, photography: twelve stock pictures carry 168 pages, four of them open 120 pages, and none shows MavensFLY's own office, people or hotels well. Second, the hero at the top of every page: white text printed over busy photos, a whole phone screen of it on 68 pages, and on the home page the main WhatsApp button is navy on a navy-tinted photo and all but invisible. Third, discipline: 20 text sizes, 4,667 hand-copied inline styles and 35 spacing values make the look hard to refine. I give exact values for a tighter design system and section-by-section layouts for the home page, the Umrah page and the package page; nothing visual should ship without the owner approving screenshots.

Reported 19 issues. Skeptic: 7 confirmed, 9 corrected, 3 relabelled, 0 refuted, 2 added. Full report: `docs/enterprise-audit/agents/04-visual-design.md`.

Skeptic's view of this report: This is a careful report: every count I re-ran matched (4,667 inline styles, 40 unreadable labels, 68 over-tall phone banners, the photo usage figures), its contrast measurements were made properly with the bottom bar hidden, and it invents no credential, review or search figure. Its weak points are four. It rates as High two things that are real but not urgent (patchy contrast and tall banners, where every comparable finding in the audit is Medium). It undercounts its own best finding: the navy-on-dark button is on 58 pages, not one, and the fallback-font button is 311 buttons, not one. Two of its build instructions for the package page would cause a script error on the three Umrah package pages if followed literally, because the page script writes to the elements it says to remove, and that same script, not the page text, is what cuts the itinerary lines. And its warm-gold palette option asks the owner to reverse his own recorded instruction of 7 July 2026 (no gold text) without telling him. Fix those and the report is safe to build from; nothing visual should ship without the owner's approved screenshots, as it says itself.

Working well, keep it:
- One coherent brand look on all 168 pages: navy #102748 with blue, Montserrat headings and Nunito text. Keep it. (evidence/SWEEP.md: Nunito 615,709 characters, Montserrat 36,939; the same header, cards and footer in every first-screen screenshot.)
- A real foundation of named design values already exists in the stylesheet: colours, three shadow levels, motion timings, content width. Build on it rather than replace it. (assets/css/site.css lines 2-25 (:root).)
- No sideways scrolling and no layout jump on any page at phone, tablet or desktop width. (evidence/SWEEP.md: horizontal overflow 0 pages at all three widths; layout shift 0 on listed pages.)
- Package cards get the hierarchy right: photo, name, days, a large price with 'from - per person', one button. The navy VIP card marks the top tier well. (My phone screenshots sheets2/home--mobile-1.jpg and -2.jpg; umrah-packages--desktop-s02.jpg.)
- Honest photo captions and credits ('Representative photo - not a MavensFLY group', photographer named). Rare in this market and worth keeping in any redesign. (Caption pill on 96 page heroes (contrast_all.json 'credit'); visas__united-kingdom--desktop-fold.jpg.)
- Restrained motion that respects the 'reduce motion' setting: 100/200/300 ms timings, a 2 px hover lift only on devices with a mouse, press feedback on buttons. (assets/css/site.css lines 17, 44, 48, 110 and two prefers-reduced-motion blocks (lines 262 and 455).)
- App-like phone controls: a bottom bar with a raised Enquire button, and on package pages a fixed price bar with one action. (package__umrah-economy-15--mobile-s02.jpg; sheets2/package__umrah-economy-15--mobile-1.jpg.)
- Buttons are a consistent 48 px tall with 10 px corners everywhere, comfortably tappable. (extra.cjs on the home page: every visible button 48 px high, radius 10 px.)

Could not check: The staff console's design: outside this charter (public site only); Scrolling screenshots of every one of the 168 pages: I examined first screens of all pages and full scrolls of the key templates only; How the site looks on real phones in daylight, on iPhone Safari, or on low-end Android screens: only desktop Chromium emulation was available; The opened states of the mobile menu, the Enquire sheet and the 'Get the app' sheet: not opened in this pass; Whether better photographs exist: MavensFLY's own photo archive, licences for the current stock photos and any brand guideline document were not available; Logo artwork quality and vector source: only the two PNG files on the site were seen

### Agent 05 — Technical Architecture & System

The public site is fast, simple static HTML and its shared parts are still identical on all 168 pages, so the base is worth keeping. But it was promoted from a preview by hand-editing files, and that shows: the Umrah visa form customers can reach takes a passport and a receipt and saves nothing, while the 19 visa forms that do save have no link to them; the booking page says 'Booking received' before anything is saved; each price lives in up to 45 files and the scripts overwrite what the page says. Behind it, the staff console's price and bank editors no longer change the public site, public forms write into the database unchecked, the public site has no automated checks or staging, and the console's own checks have failed on every push since 2 October. The fix is not a rewrite: repair the two broken journeys, add a safety net of checks, then move to one data file with templates and a small intake service.

Reported 23 issues. Skeptic: 14 confirmed, 8 corrected, 1 relabelled, 0 refuted, 2 added. Full report: `docs/enterprise-audit/agents/05-architecture.md`.

Skeptic's view of this report: This report is reliable: I re-ran or re-read the evidence for all 23 issues and found no invented figure, no claim about Google indexing, no unverified company credential and no lab number passed off as field data; both customer-facing failures (the Umrah visa form that saves nothing and 'Booking received' shown before the save) reproduce on the local copy. Fourteen issues stand as written, nine need a change and none is refuted. The main thing to fix is in the remedies, not the findings: several fixes were marked as needing no approval or were written so that they would change booking numbering, record fields or the database rules, or break something that works (loading the wiring on the Umrah visa page does nothing because the script listens to a different form; moving the receipt field hides receipts from staff; redirecting the admin host kills campaign pages). The specialist also missed that campaign pages made in the console now lead to 'Page not found' on the public site.

Working well, keep it:
- Static HTML with clean addresses: every page is a plain file, fast to serve and fully readable by search engines without scripts. Keep this. (evidence/LIVE.md: 167 routes return 200, 'live body equals repo file: 168 of 174' (the other six are the redirects); median time to first byte 246 ms from the audit container.)
- The shared frame has not drifted: header, footer, top bar, enquiry sheet, tracking snippet, fonts and company data are byte-identical on all 168 pages. (My block hashes (scratch blocks.py, head_variants.py): 1 variant each across 168 pages; the only differences are the active tab and page-specific data.)
- No script errors and no broken internal links or images anywhere on the site. (evidence/SWEEP.md: 'Pages with console errors, script errors or failed requests (1)', and that one is the deliberate 404 test; evidence/INVENTORY.md: 'Broken internal links (0)', 'Broken asset referen)
- A sound safety design for the database connection: saving is switched on only on the two production hostnames, a second flag is required for the production project, and every other address stays dormant. (assets/js/mf-production-config.js line 37 and mf-firebase.js line 58; confirmed on the local copy, where the console logged 'Booking not written' and no request left the browser.)
- Pages stay light: no framework, the database library is fetched only at the moment of submitting a form, and its version is pinned. (assets/js/mf-firebase.js line 35 (pinned 10.14.1, dynamic import); all 15 scripts total 149 KB uncompressed, four of them (81 KB, about 30 KB compressed) on every page.)
- The tracker is designed for privacy: it goes through the API with a rate limit and a fixed list of fields, and the underlying records cannot be listed by the public. (assets/js/mf-track.js lines 14-28 (contract, 30 lookups a minute, allow-list); firestore.rules lines 335-336 (get and list for staff only).)
- The server already closes the gap between bookings and the tracker, with idempotent, well-commented code. (functions/booking-track-mirror.js lines 16-19 and server/triggers.js lines 438-460; unit test tool/rules/bookingtrack.test.mjs exists.)
- The staff console reads public records defensively and limits its lists, so one malformed record cannot crash the leads screen. (lib/features/admin/admin_providers.dart lines 165 and 271 (.limit(250); typed readers that treat wrong types as missing).)

Could not check: Coolify and Cloudflare dashboards (no account connected): whether the site auto-deploys on every push, cache rules, firewall, how .git is kept out of the image, server size and location; The Firebase console: the plan (free or paid), database size and usage, the rules that are actually live (CI has not published rules since 2 October), any backup configured there; Which commit the API and the console are running: admin.mavensflytravel.com/version.txt answers 'unknown', and I did not query the API host; Whether the booking-to-tracker copy on the server is deployed and working live: I did not call api.mavensflytravel.com (not a host I was cleared to probe) and made no test booking; The second staging hostname in mf-staging-config.js (an sslip.io address): not contacted; The Google Tag Manager container: what it records on WhatsApp and phone clicks is not visible from the code

### Agent 06 — Pre-rendering, SSR & Frontend Performance

The public site is built the right way for speed: every page is complete HTML before any script runs, nothing jumps on phones (layout shift 0 on all 168 pages), scripts are light and desktop passes all three targets in the lab. On a phone with slow mobile data, however, the lab test shows the main picture arriving in 3.9 to 7.0 seconds on all 16 tested pages against a target of 2.5 (Lighthouse, simulated slow 4G, from a US test server; lab numbers, not real visitors). The causes are few and fixable without changing the design: oversized picture files, nine off-screen pictures loaded up front on the home page, the top picture marked "load last" on 166 pages, heavy logos and a Google font stylesheet. On a private copy with the fixes applied the main picture arrived in 2.6 s instead of 8.5 s on the home page and 2.7 s instead of 7.7 s on the packages list. While testing I also found three display bugs caused by scripts rewriting finished pages: /visas and /faqs print a list twice and /umrah-packages loses its "Book now" buttons.

Reported 16 issues. Not yet re-checked by a skeptic. Full report: `docs/enterprise-audit/agents/06-performance.md`.

Skeptic's view of this report: (in progress)

Working well, keep it:
- Pages are real, finished HTML. No framework has to run before content appears. (Real-browser comparison on the local copy: on 160 of 167 pages the main content is identical with scripts off and on; the other 7 are the 3 booking pages and the Umrah visa page (bank details added by)
- Nothing jumps while the page loads on a phone. (CLS 0.000 on all 16 phone pages in LIGHTHOUSE.md and 0 on all 168 pages at phone and tablet width in sweep.json; site.css sets aspect-ratio on card images. Desktop maximum 0.022.)
- Scripts are light and do little work, so taps should respond quickly. (Total Blocking Time 26-107 ms (median 62 ms) across 28 live phone runs; first-party script is about 30 KB compressed on 142 pages; no scroll, resize or timer loops in assets/js; the Firebase SDK is do)
- HTML is small and well compressed. (LIVE.md: every page is 4.4-8.6 KB on the wire with Brotli (14-34 KB uncompressed); DOM size median 286 elements.)
- Modern delivery basics are in place. (HTTP/2 on every request and HTTP/3 advertised (alt-svc h3) in live.json; no redirect on canonical addresses; back/forward cache eligible in 28 of 28 phone runs; no console errors; no third-party cooki)
- Desktop already meets all three targets in the lab. (LIGHTHOUSE.md desktop rows: LCP 1.1-1.7 s, TBT 0 ms, CLS at most 0.009 on the six tested pages.)
- The home page banner is prioritised correctly; it is the pattern to copy to the other 166 pages. (index.html line 126 uses fetchpriority="high" with no lazy-loading; Lighthouse passes "LCP request discovery" on / only.)
- Fonts are requested sensibly: two files, swap enabled, preconnect present. (Google stylesheet uses display=swap; Lighthouse font-display passes in 28 of 28 runs; only Montserrat and Nunito Latin files are fetched (75 KB).)

Could not check: Real-visitor (field) Core Web Vitals: no CrUX data and no access to the Cloudflare dashboard, which is collecting them; INP: cannot be measured in a lab; I report Total Blocking Time and a lab tap test instead; Speed from inside Pakistan on a real mid-range Android phone: all tests ran from a US cloud container with emulated phone and network; Where the Coolify origin server is and how Cloudflare is configured (plan, cache rules, browser cache TTL, HTTP/3, Early Hints): no dashboard access; The cost of Tag Manager with analytics hits flowing: hit endpoints were blocked in the live runs and Tag Manager itself was blocked in my local runs, as the audit rules require; Repeat-visit timings and behaviour over a real deploy

### Agent 07 — Technical SEO

The foundations are sound: every one of the 167 real pages has one title, one description, one main heading and one correct canonical address, unknown addresses return a true 404, and all text and links are in the HTML without needing scripts. The biggest problem is linking: 88 of the 167 pages (53%) cannot be reached by following links from the home page, 40 of them have no link from any page, and the visa page sends 19 countries to WhatsApp instead of to the site's own 19 country pages. The move from the old storefront to the static site on 21-28 November 2026 also dropped several protections: the 'keep out of Google' rule on 23 form pages, four old-address redirects, the logo file named in the structured data and a sitemap with correct dates, while the six redirects that survived now pass through an insecure http hop. Old copies of the site still answer on three other hostnames. I have no Search Console access, so nothing here is a statement about what Google has actually indexed.

Reported 22 issues. Skeptic: 18 confirmed, 4 corrected, 0 relabelled, 0 refuted, 1 added. Full report: `docs/enterprise-audit/agents/07-technical-seo.md`.

Skeptic's view of this report: This is a careful, reliable report: all 22 issues trace to real files or live responses, nearly every count I recomputed from the raw HTML reproduced exactly, the proposed nginx rules worked when I ran them in a private server against the real site folder, and it makes no claim about Google's index, rankings or traffic. 18 issues are confirmed as written and 4 are corrected: the FAQ issue counted its 'answers differ' pages twice (16 pages, not 32), the share-tag fix would miss one page that uses a different escaped character, the news fix would delete a template the announcements script still needs, and the IndexNow entry says nothing sends notifications when the staff console's build still does, with a stale list. The main thing to fix is overlap rather than accuracy: about half of the issues (the orphan pages, the old hosts, the form pages open to Google, the missing logo file, the city-agency data, the empty pages, the 'Live URL' label, /services, IndexNow and the pre-publish check) are also reported by other specialists and should be merged in the register. One finding is added: the hidden breadcrumb data and the visible trail disagree on 90 of 137 pages, which the breadcrumb fix must settle first.

Working well, keep it:
- Every real page has exactly one title, one meta description, one H1 and one canonical tag that points to itself in the clean https form; no duplicate titles, none over 60 characters, no description over 160. (inventory.json, 167 real pages: canonical count 1 on all, canonical_self false on none, 0 canonicals with a trailing slash or non-https, og:url equals canonical on 167; INVENTORY.md sections 'Duplicat)
- Unknown addresses return a real 404 status with a branded page that carries noindex and no canonical, including unknown names inside real folders. There are no soft 404s on the main host. (LIVE.md 'Paths that should not exist': /this-page-does-not-exist-zz9, /umrah-packages/no-such-package, /package/no-such-id and /apply-visa/nowhere all return 404 with the 11,184-byte 404 page; 404.htm)
- http to https and www to the bare domain are clean single permanent redirects that keep the path and the query string. (LIVE.md 'Host and protocol variants': http://mavensflytravel.com/umrah-packages?a=1 and https://www.mavensflytravel.com/umrah-packages?a=1 each take 1 hop to https://mavensflytravel.com/umrah-packages)
- The site is plain HTML: all text and every internal link is in the page source. Scripts add no links and never change the title, description, canonical, robots tag or H1. (My rendered crawl of all 167 real pages and the 404 page on the local copy (scratch file render.json): title, canonical, robots, description and H1 identical before and after scripts on every page; th)
- robots.txt is served exactly as written, blocks nothing a search engine needs (CSS, scripts and images are open), names the sitemap, and search and AI crawlers receive the same pages as visitors. (live-robots.txt is byte-identical to robots.txt in the site repository (diff shows no difference); LIVE.md 'What crawlers and link-preview bots receive': Googlebot, Bingbot, GPTBot, ClaudeBot, Perplex)
- The sitemap is valid, lists only live pages in their canonical form and carries no ignored extras (priority, changefreq). (sitemap.xml parses as XML with 133 URLs; INVENTORY.md 'Sitemap URLs with no file on disk (0)'; all 133 return 200 in LIVE.md; none is a redirect stub or noindex page.)
- Internal links are written consistently: all 4,910 on the 167 real pages are root-relative, lower case, without trailing slash, parameters or nofollow, every one has link text, none is broken and none points at a redirected address. (inventory.json anchors: 0 internal hrefs with a trailing slash, index.html, query string, upper case or relative form; 0 nofollow; 0 without text; INVENTORY.md 'Broken internal links (0)'; 0 links to )
- Structured data is present on every real page, parses cleanly, and the prices in it match the prices a visitor sees. There is no invented rating or review markup. (inventory.json: jsonld_errors empty on all pages; my comparison of all 22 Product blocks that state one price (10 on package pages, 12 on other pages; two more blocks state a price range) found the ma)

Could not check: What Google or Bing has actually indexed, crawl statistics, and which old addresses still receive visits or have links pointing at them: no Search Console, Bing Webmaster or server-log access; Cloudflare settings (Always Use HTTPS, redirect rules, bot settings, cache rules): no dashboard access; only their visible effect on responses was measured; Google's own Rich Results Test and URL Inspection: not run (they need a browser session and, for inspection, the Search Console account); validity was checked by parsing the markup and comparing it wi; How WhatsApp and Facebook actually draw the link preview: not observed inside those apps; I report what the tags contain after normal HTML decoding; The rendered content of the old Flutter app on mavensfly.web.app and mavensfly.firebaseapp.com: only the raw responses were read, the app was not opened in a browser so that no test visit or lead coul; staging.mavensflytravel.com: it did not answer during the live checks (status 0), so its behaviour is unknown

### Agent 08 — On-page SEO & Keyword Strategy

The writing on most pages is honest, specific and well titled: every page has its own title and description, prices are stated up front, and the Ramadan 2027 and city Umrah pages are aimed at real searches. The problem is structure, not prose: 89 of the 168 pages cannot be reached by links from the home page, the Visas page sends customers to WhatsApp instead of the 19 country pages (and lists every country twice), and several search needs are split across competing pages — ten pages for three Umrah products, five for the Umrah visa, two per city. In December 2026, 37 titles still say 2026, the Hajj page urges action before a deadline that passed on 30 November, and builder's notes such as "Live URL" and "placeholder wording" are shown to customers. In 24 searches run on 2 December 2026 the site did not appear once, not even for its own name; that was a US-based search tool, so the owner needs Google Search Console to see the true picture in Pakistan.

Reported 18 issues. Skeptic: 11 confirmed, 4 corrected, 3 relabelled, 0 refuted, 1 added. Full report: `docs/enterprise-audit/agents/08-onpage-keywords.md`.

Skeptic's view of this report: This is a reliable report: every count I recomputed from the inventory and the site files matched (89 unreachable pages, 37 titles, 166 labels, 32 cut-off descriptions, 179 near-duplicate pairs), the search observations are honestly labelled as a US tool and not Google, no search volume, ranking or company credential is invented, and the 167 recommended titles contain no duplicates, no over-long text and no unsupported claim. The main thing to fix is one unsafe instruction: deleting the 'Live URL' label as written stops the scripts on 33 pages and leaves the booking page half-filled, and the new headings for the three Umrah package pages are overwritten by a script, so both changes must include the script lines (reproduced on the local copy). Three issues were marked more urgent than the evidence supports - the 2026 titles, the Hajj page and the Umrah packages page are Medium, not High - and the photo counts were uses, not pages. One gap was added: 15 destination guides name a country's visa in the link text and send the reader to the general Visas page instead of the country page that exists.

Working well, keep it:
- Every page has its own title, description and exactly one main heading; no title is over 60 characters and no description over 160. (evidence/INVENTORY.md: Duplicate titles (0 groups), Missing title (0), Missing meta description (0), No H1 (0), More than one H1 (0), Title longer than 60 characters (0), Description longer than 160 c)
- Real prices appear in titles, descriptions and the first sentence of the page — exactly what a searcher comparing agents wants to see. (e.g. title of /package/dubai-tour "Dubai Tour from Lahore — 5 Days from PKR 245,000"; /umrah-cost-from-pakistan opens "Umrah from Pakistan costs from PKR 285,000 per person"; /flights opens with the P)
- The Ramadan 2027 page is a model seasonal page: year and "price in Pakistan" in the title, dates, three price bands, nine questions. (ramadan-umrah-packages-2027/index.html line 20: "Ramadan Umrah Packages 2027 Price in Pakistan | MavensFly"; 932 words; 16 pages link to it (evidence/inventory.json).)
- The 12 "Umrah packages from <city>" pages contain genuine local detail and say plainly that the office is in Lahore. (umrah-packages/karachi/index.html: "the office is in Lahore, the service is not"; airport codes, flight times and nearby towns differ per city; similarity between these pages with the city name neutra)
- Country visa pages are substantial: fee table, documents, common refusal reasons and questions on each. (evidence/inventory.json: /visas/<country> pages run 452–730 words with FAQPage and Service data; e.g. visas/uae/index.html line 155 fee table.)
- Roman-Urdu passages match how many Pakistanis type, and are used sparingly. (umrah-cost-from-pakistan: heading "Umrah ka kharcha kitna hai?"; umrah-packages/21-days-umrah: "21 din ka Umrah package — keemat" (evidence/inventory.json headings).)
- Honest wording that should be kept: no invented prices, clear "from" rates, "representative photo" labels, "we do not publish a figure we cannot stand behind". (umrah-packages/5-days-umrah (evidence/main_text.json): "No fixed 5-day from-price is published here … we do not publish a figure we cannot stand behind."; hajj-packages: "Explainer only — no Hajj pack)
- Old addresses redirect to the right new pages and are kept out of the index. (_redirects in the site repository (/umrah → /umrah-packages, /about-mavensfly → /about …); evidence/INVENTORY.md "Pages with a noindex robots meta (7)" lists the six stubs and 404.)

Could not check: Real rankings, impressions and clicks: Google Search Console, Bing Webmaster Tools and Google Analytics are not connected; What a customer in Pakistan sees on Google: the search tool available is US-based and is not Google; Bing and Google result pages could not be read by an automated reader; Whether Google has indexed the pages at all (another specialist covers indexing); Search volume and difficulty for any keyword: not reliably available without a paid keyword tool or Search Console; Whether the prices, fees, visa rules, Hajj dates, "monthly group departures" and "Government Registered" statements on the site are true — these are claims on the website, not facts I could verify; Structured data correctness, page speed, mobile layout, security and the booking and visa forms — covered by other specialists; mentioned here only where they change keyword targeting

### Agent 09 — Answer Engine Optimization

The site already has a lot of answer material: 298 visible question-and-answer rows on 74 pages, consistent Umrah prices and visa timings, a strong cost page, a strong Ramadan page and a Hajj page that dates and sources its figures. AI crawlers are allowed in and receive the pages. What holds it back is form and trust, not volume: all 26 guides open with a slogan while their ready-made answer sits in hidden data, one important question (mahram) is asked and not answered, visa fee answers contradict the fee tables on 11 pages, and no price or rule anywhere shows when it was last checked. Google removed the FAQ display in May 2026 and the HowTo display in 2023, so the marked-up questions cannot earn extra space; the gain is in visible, dated, direct answers under question headings.

Reported 11 issues. Not yet re-checked by a skeptic. Full report: `docs/enterprise-audit/agents/09-aeo.md`.

Working well, keep it:
- The cost page is a model answer page: the answer comes first, then tables, then the same answer in Roman Urdu (umrah-cost-from-pakistan/index.html line 137: a 48-word opening that states the price, the package and what is included; two captioned tables; heading 'Umrah ka kharcha kitna hai?')
- The Hajj page dates and sources its figures inside the sentence, under a question heading (hajj-packages/index.html line 156: 'as announced by the Ministry of Religious Affairs in August 2026'; heading 'How much does Hajj cost from Pakistan?')
- Core facts are consistent across the site (PKR 285,000 appears on 42 pages and the national prices 285,000 / 425,000 / 695,000 never vary; three city pages (Peshawar, Multan, Faisalabad) give a slightly higher city price and say why. '3–7 work)
- The Ramadan 2027 page answers the season's questions directly (ramadan-umrah-packages-2027/index.html: nine questions, dates given 'subject to the sighting of the moon', three price bands each labelled 'Indicatively' and 'confirmed before booking')
- Every visa page opens with the three facts people ask for (visas/uae/index.html line 137: 'Visit visa (30/60 day) for Pakistani passport holders — 3–5 working days, stay 30 or 60 days', followed by a fee table and a documents list; same pattern on all 19 coun)
- Questions and answers are plain text in the page, not loaded by script (298 question rows (<details>) in the HTML of 74 pages; readable by any crawler without running JavaScript)
- AI answer engines are deliberately let in and receive the real pages (evidence/live-robots.txt allows GPTBot, ChatGPT-User, OAI-SearchBot, PerplexityBot, ClaudeBot and Google-Extended; evidence/LIVE.md lines 406–414: each receives status 200 and the full page)
- No page blocks snippets (inventory.json: no page carries nosnippet or max-snippet; 7 pages are noindex, none of them answer pages)

Could not check: Which questions actually bring visitors, and whether any page appears in an answer box or AI summary: needs Google Search Console (not connected); Google Pakistan results and 'People also ask' boxes as seen from Pakistan: the search tool available is US-based; question phrasings come from the titles of pages it returned, not from Google's questi; Search volumes for any question: needs a paid keyword tool or Search Console; How ChatGPT, Perplexity, Gemini or voice assistants currently answer questions about MavensFLY or its topics: not tested (would need accounts and repeated prompts; results vary by user and day); Whether the rules the site states (visa validity, vaccination proof, mahram, self-service) are correct today: only the owner or an official source can confirm; I compared with public news and travel p; Urdu-script queries: not researched

### Agent 10 — Generative Engine Optimization

An AI system can open and read every page of the site, and what it reads is honest and plainly written. But it cannot learn who MavensFLY is with any confidence: the name, what is sold and the starting year are stated differently in four places, no register or number backs 'Government Registered', and outside the website the only page I could find about the company on 3 Dec 2026 was a job advert. The 26 guides, the pages most worth quoting, show no author, no date and no source, and not one page on the site links to an official body. The three things that matter most: one approved 'Company facts' statement used everywhere (A10-01), names, dates and sources on the guides and price tables (A10-02, A10-03, A10-05), and a slow, legitimate build-up of independent places that confirm the company exists (A10-06).

Reported 11 issues. Skeptic: 3 confirmed, 6 corrected, 2 relabelled, 0 refuted, 1 added. Full report: `docs/enterprise-audit/agents/10-geo.md`.

Skeptic's view of this report: This is a careful and honest report: every count I re-ran against the 174 HTML files, the 26 guides, the 50 price tables and the 300 marked-up questions came out as stated or within a few words, nothing is invented, no claim is made about what Google has indexed, the licence list is correctly described as proving nothing, and no advice breaks a hard rule. Its weakness is in the fixes, not the findings: the Saudi health-ministry address it tells the owner to cite returns 404 (the working one has a hyphen), the Hajj Policy PDF does not contain the quota or prices it is offered as the source for, the stored llms.txt it calls careful has Ramadan dates ten days off the website, and the robots.txt issue tells the owner the file already keeps his text out of AI training when it allows GPTBot, ClaudeBot and Google-Extended. Two labels were adjusted (A10-02 High to Medium, A10-05 verified to recommendation), and the claims about how AI assistants choose what to quote are professional judgement that nobody measured. The main thing to fix: check each page against its official source before adding a source link, because doing that once found a requirement the health guide leaves out (A10-91); and merge A10-03 with A12-04, A10-06 with A08-16 and A13-10, A10-07 with A11-08, and A10-08 with A11-04 so the owner reads each point once.

Working well, keep it:
- AI answer engines are invited in by name and receive the full page, the same as a visitor. (robots.txt lines 12-46 allow GPTBot, ChatGPT-User, OAI-SearchBot, PerplexityBot, Perplexity-User, ClaudeBot, Claude-User, Google-Extended and Bingbot; evidence/LIVE.md lines 406-414 show GPTBot, Claud)
- Everything is in the page itself; nothing important needs JavaScript to appear. Keep the static pages. (Comparing evidence/sweep.json (words a browser renders) with evidence/inventory.json (words in the HTML): no page gains meaningful text from scripts except /visas, where a script repeats the list (A07)
- One phone number and one office address, the same on every page and in the hidden business data. (+92 325 7359610 in all 1,098 WhatsApp links and 388 call links (A02-07); one identical TravelAgency block with a stable identity '#agency' on 167 pages (index.html lines 43-72).)
- The home page opens with a clean one-sentence definition of the business. (index.html line 131: 'MavensFly Travel & Tours is a Pakistani travel agency for Umrah packages, Umrah visa processing, international tours and visit visas.')
- The guides are honest, specific and written from experience, and they warn against the tricks of the trade. This voice is worth more than any markup; keep it. ('no agent — including us — can issue a Rawdah permit outside the official system. Anyone who offers to sell you one is selling something they do not have' (/guides/nusuk-app-guide); 'No honest agency )
- The Hajj page is the model for citable content: figures, dates, the source named, and a clear line between national prices and the company's own. (/hajj-packages: 'Hajj Policy 2027–2030 was announced on 29 July 2026', '179,210 places', 'These are the national scheme prices, not ours'. It needs only a link to the Ministry and the expired deadline)
- No invented reviews, ratings or awards in the structured data. (Type census of evidence/inventory.json: 0 Review, 0 AggregateRating; /reviews says 'No reviews published yet'.)
- Outside /about, the wording avoids empty superlatives. ('most trusted', '10K+', '10+ Years' and 'since 2014' each appear on one page only, /about (A01-11, A02-06). Of 57 uses of 'best' on 34 pages, almost all are 'best time to visit' or 'a screenshot works)

Could not check: What ChatGPT, Gemini, Google AI Overviews, Copilot, Meta AI or Perplexity actually say about MavensFLY to a user in Pakistan: I have no access to them as a customer sees them (A10-11); Whether any AI crawler has visited the site, and how often: needs server logs or the Cloudflare dashboard, neither available; Whether Google or Bing have the pages in their index: needs Search Console and Bing Webmaster Tools (A08-16); Google Pakistan results: my search tool searches from the United States and is not Google; The three social profiles and the Google Business Profile: they did not appear in search and colleagues could not open them (A02-07, A13-10); Whether each rule stated in the guides is correct today: I confirmed official sources exist but did not check every sentence against them

### Agent 11 — AIO & AI Search Readiness

The basics are right and should be kept: every AI crawler I could test receives the full page, and the pages read the same with scripts switched off, so nothing is hidden from machines. The weaknesses are about trust in the facts, not access: an older copy of the site with a different Dubai visa fee is still served on the staff address and welcomes AI crawlers by name; no page gives a machine a true 'last changed' date; and visa fees exist as data only in sentences that disagree with the page's own table. One layer could not be checked, Cloudflare's AI-crawler switches, and nothing measures AI visits or citations yet. llms.txt and similar fashionable files are not worth priority: Google says it ignores them and no other provider says it reads them.

Reported 8 issues. Not yet re-checked by a skeptic. Full report: `docs/enterprise-audit/agents/11-ai-readiness.md`.

Working well, keep it:
- Every AI crawler name tested receives the full, identical page. Keep robots.txt's named 'Allow' entries. (LIVE.md lines 400-414 (Googlebot, Bingbot, GPTBot, ClaudeBot, PerplexityBot: 200, same bytes). My 12 extra names on 3 Dec 2026 (OAI-SearchBot, ChatGPT-User, Claude-User, Claude-SearchBot, Perplexity-U)
- robots.txt names the crawlers that matter for answers and blocks none of them. Crawlers it does not name (Claude-SearchBot, DuckAssistBot, Applebot, Meta's user-request fetcher) are allowed by the general rule. (robots.txt lines 8-46; OpenAI's page says OAI-SearchBot 'is for search' and ChatGPT-User is for user actions; Anthropic's lists ClaudeBot, Claude-User and Claude-SearchBot; Perplexity's lists Perplexi)
- The site does not need scripts to be read. This is the single most valuable property for AI crawlers, which fetch HTML and do not run scripts. Do not move content into scripts. (20 key pages compared on the local copy with scripts off and on: 17 identical line for line; the only differences are the doubled lists on /visas and /faqs and three removed 'Book now' links on /umrah)
- FAQ answers are in the HTML even though they are folded shut on screen, so machines can read all of them. (faqs/index.html: 24 answer panels (details elements) hold about 790 words of answers in the HTML while folded shut on screen. inventory.json counts 1,394 words in the HTML; sweep.json counts 811 visib)
- Every typed price in the hidden data matches a price shown on the same page. (Script over inventory.json and main_text.json for all pages: every Offer price, low price and high price is present in the page's visible text (0 mismatches).)
- Prices and visa fees sit in real HTML tables with header cells, and all 20 visa country pages have a fee table. (grep for class="fee-table" finds 20 of 20 country pages; visas/uae/index.html line 155 has thead, th and six fee rows.)
- Phone and WhatsApp are plain links on every page, so an assistant or agent can hand the customer the contact directly. (inventory.json: 0 pages without a wa.me link; tel:+923257359610 present in header and footer.)
- Pages are small and fast for crawlers, and the server answers 'not changed' correctly. (live.json: home 31 KB, Umrah hub 27 KB, first byte in 0.23-0.44 s; If-Modified-Since request on 3 Dec 2026 returned 304.)

Could not check: Cloudflare dashboard (AI bot policies, managed robots.txt, AI crawler report): no access; see A11-03; Whether real, verified AI crawlers are treated like my look-alike requests: needs Cloudflare's report or server logs; Which AI crawlers have actually visited, and how often: no server logs; Whether Bing has the site in its index: my one public check returned unrelated results and proves nothing; needs Bing Webmaster Tools; What ChatGPT, Gemini, Copilot, Perplexity or Meta AI say about MavensFLY today: not tested here; A10-11 gives the owner the eight questions; Google AI Overviews for Pakistan: cannot be viewed from this location; needs Search Console

### Agent 12 — Google Search & Indexing

Nothing on the site blocks Google: all 167 real pages answer 200, name themselves as the official address, can be read without scripts, and robots.txt and the sitemap are served correctly. A Google ownership record sits in the domain's DNS, so a Search Console property very probably exists, but its last recorded reading was 16 November, before the site was replaced on 21-28 November; nobody knows which pages Google holds today, and I state none as indexed or not indexed. The risks are in what Google is offered: 47 of 167 open pages are forms, empty pages, repeats or city copies; 58 of the 133 sitemap addresses have no link path from the home page; the About and policy pages have no links; advice pages cite no source; and three older copies still answer on other addresses. Seven days is enough to publish the ready fixes, resubmit the sitemap and get about ten key pages re-read; it is not enough to move rankings, and none is promised.

Reported 9 issues. Skeptic: 3 confirmed, 6 corrected, 0 relabelled, 0 refuted, 2 added. Full report: `docs/enterprise-audit/agents/12-google-indexing.md`.

Skeptic's view of this report: A careful and honest report: it never says a page is or is not in Google, invents no search volume, ranking or score, labels its web searches as weak, and every Google sentence it quotes is word for word in Google's pages. All nine issues are real; three stand as written and six needed a correction, none of them to the central finding. The main thing to fix is the Search Console checklist and sprint: the property covers the staff address too, so the indexing numbers must be read with the 'All submitted pages' filter, the 'before' readings (steps 5, 6 and 10) are missing from Day 1, and the DNS record re-verifies only the Google account that created it. Elsewhere a risk is written as a fact in A12-02 and A12-05, a penalty is overstated in A12-07, and the Product fix in A12-06 would delete the only price data of the Ramadan offer. Two small gaps are added: the staff sign-in address and four old visa addresses.

Working well, keep it:
- Nothing blocks Google. Every real page answers 200, declares its own address as canonical and has no accidental 'noindex'. (inventory.json: 167 real pages, 167 with a self-referencing canonical, robots tag present only on the 6 redirect files and 404.html; live.json: 167 answer 200.)
- Unknown addresses return a true 'not found' (404), not a 200 page. (LIVE.md 'Paths that should not exist': /this-page-does-not-exist-zz9, /package/no-such-id and /apply-visa/nowhere all 404.)
- The page text is in the HTML itself. Google does not need to run scripts to read it. (SWEEP.md 'Words in the HTML file against words visible': only /visas gains a large block of text from a script (+371 words, the duplicate list in A07-12); on the other pages the HTML holds as many wor)
- robots.txt is served exactly as written in the repository, welcomes Googlebot and Bingbot, and names the sitemap. (LIVE.md 'Crawler and well-known files': /robots.txt 200, 1,547 bytes, '= repo yes'; robots.txt line 78.)
- http and www addresses reach the real address in one permanent redirect. (LIVE.md 'Host and protocol variants': http://mavensflytravel.com/ and https://www.mavensflytravel.com/ each 301 in one hop to https://mavensflytravel.com/.)
- Internal links are clean: none uses a tagged address, a trailing slash or an address that redirects. (My count over inventory.json: 0 of 4,949 internal links carry a query string or trailing slash or point to one of the 6 redirect files.)
- Every page has its own title and description; no two titles are the same. (INVENTORY.md: Missing title 0, Missing meta description 0, Duplicate titles 0 groups.)
- Prices in the product data match the prices people see on all 10 package pages. (My comparison of each Product block's price in inventory.json with the page text in main_text.json: 10 of 10 match.)

Could not check: Whether any page is or is not in Google's index: no Search Console access; a 'site:' query in the available search tool is not Google and returned nothing usable; Google Search Console reports of any kind (indexing, crawl stats, manual actions, performance, structured data): no account connected; Bing Webmaster Tools: no account connected; What Google Pakistan shows for the brand name on a phone in Lahore: the search tool is US-based; Whether Cloudflare challenges or slows the real Googlebot: only a request labelled as Googlebot from a cloud server was tested (it received 200); the Cloudflare dashboard and server logs are not avail; Accuracy of the visa and Umrah rules stated on the 46 advice pages: needs the official sources and the owner

### Agent 13 — Local SEO & Google Business

MavensFLY has the right raw material for local search: one real Lahore office address and one phone number, written the same way on every page, and no fake reviews or fake branch addresses anywhere. What is missing is proof: the site has no map, no directions link, no opening hours, one office photo and a reviews page that says there are none, and the Google Business Profile could not be seen from outside (not found in web search on 2 December 2026), so the owner must confirm its state. The biggest risk is the set of eleven 'travel agency in <city>' pages: they say MavensFLY is a local agency in cities where it has no office, are 88–94% repeated text and are linked from nowhere else on the site; they should be merged into the more honest 'Umrah packages from <city>' pages, keeping only the Lahore page. The name of the business is also written in at least seven ways, including a mismatch between the site and the bank accounts.

Reported 17 issues. Skeptic: 10 confirmed, 6 corrected, 1 relabelled, 0 refuted, 2 added. Full report: `docs/enterprise-audit/agents/13-local-seo.md`.

Skeptic's view of this report: This is a careful, honest report: every count I re-ran (name, address and phone variants, city-page similarity, inbound links, the broken logo address, the missing map, hours and social links) came out as stated, nothing about Google's index, rankings, reviews or licences is asserted as fact, and no advice involves fake reviews, fake addresses or new doorway pages. Its weak points are few: the 'no map' finding was rated High on an undocumented claim about how Google proves a location (now Medium), the old-address finding leans on web-index searches I could not reproduce and proposes changing a redirect on that evidence alone, and the profile checklist tells the owner to add distant cities as a service area, which Google's own guideline (about two hours' drive) does not support. The main thing to fix is that service-area advice, together with the two fixes that would lose working behaviour if applied as written (the city-page redirects that leave 11 self-pointing links, and sending profile visitors to a page with no lead-source script). Several findings repeat colleagues' work (A07-09, A07-11, A08-07, A03-18, A02-03) and should be merged, and the report missed that the staff console still holds a review queue the public page cannot show (A13-91).

Working well, keep it:
- One phone number, written the same way everywhere. Keep it. (grep over all 174 HTML files: '+92 325 7359610' appears 502 times on 168 pages; all 388 tap-to-call links and all 1,098 WhatsApp links use the same number; no second number exists anywhere on the site)
- One office address, complete, on every page, and the old web addresses carry the same one. (The full street address with city, province, postcode 54770 and country is in the structured data of 167 pages and in the footer of 168 pages. admin.mavensflytravel.com/contact and mavensfly.web.app ()
- No fake reviews, no fake star ratings and no fake branch addresses. (reviews/index.html line 137 says 'No reviews published yet.' grep finds no aggregateRating or Review markup in any file. The 22 non-Lahore city blocks deliberately carry no address, and tool/seo/check)
- Every city page admits, somewhere, that the office is in Lahore. (All 11 non-Lahore agency pages have the FAQ 'Do you have an office in <City>?' answered 'Our registered office is in Lahore.' The Umrah city pages say 'the office is in Lahore, the service is not' (um)
- The 12 'Umrah packages from <city>' pages hold real, city-specific travel facts and are worth keeping. (Each names the right airport, the realistic connection (Sargodha via Islamabad or Lahore, Quetta via Karachi), road times and, where it differs, a different price (Faisalabad from PKR 298,000; Multan )
- /travel-agency-in-lahore is a genuine local page. (It shows the real office photo, the legal name, the full address, a line of directions and the honest note 'Visits are by appointment' (travel-agency-in-lahore/index.html lines 168–170).)
- The home page answers 'Which cities do you serve?' truthfully. (index.html lines 408–409: all of Pakistan, with 'Consultation and booking happen online and on WhatsApp.')
- A real office photo, honestly labelled. (assets/office.jpg shows the office corridor with the company's standing banner. The footer credit on every page (index.html line 453) says 'Office photo: MavensFLY Lahore office (company photo)' and t)

Could not check: The Google Business Profile itself: no account access, and Google Maps returns only a script shell to audit tools. Its name, category, map pin, hours, photos, description and reviews were not seen.; Where MavensFLY ranks on the map or in results for 'near me' searches in Lahore: not measured. It needs Search Console, the profile's own statistics or a rank tracker set to Lahore; my search tool is ; The Facebook, Instagram and TikTok pages: login wall or rate limit, so their name, address and phone fields were not read.; Whether Google has indexed, ignored or penalised the city pages: needs Search Console.; Whether the office is staffed during fixed hours, has a permanent sign, and what the building is called on its own signboard: only the owner knows.; Licence or registration numbers: not verified. One public Punjab DTS file (RENEWED.pdf, created 27 Feb 2026, 404 entries) has no entry containing "Maven"; it is a list of renewals, not the full regist

### Agent 14 — Content Strategy & Copywriting

The writing is better than most agency sites in one respect that matters: on the Umrah, payment and guide pages it is plain and honest, and the three core Umrah prices are the same on every page. The weak points are accuracy and upkeep. 99 different rupee amounts sit on 122 pages with no date; the one government fee I checked (UK visa) is out of date; the refund terms contain no numbers; and the instalment offer has no cancellation terms. The home page spends its first screen on a 54-word description with no price. The fixes are mostly rewriting, not new pages: correct and date the facts, state offer and price in the first lines of five key pages, replace promises such as 'never' and '24/7' with what the team really does, and write to one style sheet.

Reported 14 issues. Skeptic: 3 confirmed, 8 corrected, 3 relabelled, 0 refuted, 2 added. Full report: `docs/enterprise-audit/agents/14-content.md`.

Skeptic's view of this report: The counting in this report is reliable: I re-ran every phrase count, price count, guide measurement and file listing at the source and they reproduce, the gov.uk fee and the Ramadan forecast were fetched again and match, and no search volume, ranking or company fact is invented. Its weakness is labelling and what it leaves out: three of four 'High' issues are Medium on the evidence, several judgements are filed as verified defects, and four findings omit facts on the same pages that soften them (the refund page does have a 15-day rule and a visa-refusal clause, the Hajj page does date its figures, the application form does explain the visa tiers, and the Umrah hub does show a price on its first screen). The FAQ count (10 of 23) does not reproduce; the page has 24 questions and A09-03's 14 of 24 is closer. The main thing to fix is to restate those four issues with the missing facts and merge A14-03, A14-09, A14-10 and A14-11 with the colleagues' issues that report the same thing.

Working well, keep it:
- An honest voice on the pages that sell Umrah. Keep it and make it the house voice. (/umrah-packages/21-days-umrah: 'we do not publish a figure we cannot stand behind'. /package/umrah-economy-15: 'No hotel name is promised on this page.' /guides/umrah-budget-breakdown: a from-price 'i)
- The three core Umrah prices are the same wherever they appear. (evidence/main_text.json: PKR 285,000 on 42 pages, PKR 425,000 on 29, PKR 695,000 on 29, always Economy 15 days, Executive 10 days, VIP 8 days. City surcharges match between /umrah-packages/<city> and )
- Secondary price ranges agree between pages. (/umrah-cost-from-pakistan gives return air fare PKR 150,000–230,000, sedan transfers PKR 15,000–25,000 and 45,000–70,000, Makkah hotels PKR 8,000–120,000+; /flights, /transport and /hotels give the sa)
- The payment message is clear and repeated consistently: bank transfer or cash, never a card online. ('We do not take online card payments — if a page ever asks for card details, it is not us.' appears word for word on 19 pages; 'No online card payment.' on 21.)
- Ramadan 2027 dates on the site agree with published forecasts and are correctly hedged. (/ramadan-umrah-packages-2027: 'an estimated 8 February to 9 March 2027, subject to the sighting of the moon'. Khaleej Times, 22 August 2026 (UAE Astronomy Centre): Ramadan expected from 8 February 202)
- The Hajj page says plainly that it does not sell Hajj and that the prices are the government's. (/hajj-packages: 'Explainer only — no Hajj packages sold here' and 'These are the national scheme prices, not ours'.)
- Guides are the plainest writing on the site and their WhatsApp button carries the guide's title into the chat. (Article text of 26 guides: 18 words a sentence, Flesch reading ease 58. The button link on /guides/best-time-for-umrah pre-fills 'I was reading your guide "Best Time for Umrah: Season by Season" and h)
- Visa processing times match between the information page and the application form. (Compared /visas/<country> with /apply-visa/<country> for 13 countries (UAE, Turkey, Schengen, UK, Malaysia, Thailand, Azerbaijan, Saudi Arabia, Singapore, Qatar, Egypt, China, Indonesia): identical wo)

Could not check: Whether any price, fee or processing time is correct: only the owner can confirm. One figure (UK visa fee) was checked against gov.uk; the US, Canada, Schengen and Hajj figures were not checked; Search demand for any topic: no keyword tool, Search Console or analytics data is connected, so the content plan is ordered by season and by sales value, not by search volume; Legal adequacy of the refund, terms and privacy wording: that needs a lawyer; Correctness of religious guidance in the guides: that needs a qualified reviewer; Quality of the Roman Urdu paragraphs beyond noting where they are; no Urdu-script content exists to review; WhatsApp message templates, quotation documents and social posts: not in the evidence pack (A02-01 covers the quotation identity)

### Agent 15 — Conversion Rate Optimization

The site is built to end every enquiry in WhatsApp, and most WhatsApp buttons inside pages carry a ready-made message, which suits the business. But only three paths save anything for staff (package booking, the trip planner and the visa application forms), two of those are almost impossible to find, and one visible form, the Umrah visa form, confirms an application and saves nothing. On a phone most landing pages show no enquiry button until two to eight screens down, the booking form demands payment proof before a price is confirmed, and nothing is measured because the Tag Manager container is empty. No conversion rate can be stated: there is no analytics access and no data is being collected.

Reported 25 issues. Skeptic: 18 confirmed, 2 corrected, 5 relabelled, 0 refuted, 2 added. Full report: `docs/enterprise-audit/agents/15-cro.md`.

Skeptic's view of this report: This is a reliable report. I re-ran every conversion path on the local copy with my own scripts and all 25 issues describe behaviour that is really there: 18 are confirmed as written, 2 need a figure or a title corrected (A15-10, A15-19) and 5 keep their facts but change label (A15-03, A15-06, A15-11, A15-22, A15-25). No conversion rate, traffic figure, ranking, credential or review count is invented, lab speed is called lab speed, and nothing proposed breaks a hard rule or changes a price. The main thing to fix is labelling: A15-06 is presented as a verified High defect although every one of the 152 pages still shows the Enquire button and the phone link on its first screen and the loss is unmeasured, so it is a Medium recommendation; and four fixes marked as needing no approval either change what visitors see or start saving visitors' numbers into the production CRM, so they need the owner's go-ahead. Two gaps are added: the document step takes one passport however many travellers are booked, and the Umrah booking form never asks the month, city or room type that set the price.

Working well, keep it:
- WhatsApp buttons inside pages arrive with a written message naming the package, tour or visa. (evidence/inventory.json: 223 of 258 WhatsApp links inside page content have pre-filled text, e.g. on /package/umrah-economy-15 'I am interested in the Economy Umrah package (15 days, from PKR 285,000))
- The 10 package and tour pages keep the price and one button fixed at the bottom of the phone screen. (My button map (agents/15/ctamap.json): sticky price bar on 10 pages; screenshot package__umrah-economy-15--mobile-fold.jpg shows 'PKR 285,000 · Economy Umrah · from · per person · Enquire'.)
- Honest, clear price language: 'from · per person', quad-sharing explained, and an 'included / not included' list on every package page. (package/umrah-economy-15/index.html lines 154-164: 'What is included — and what is not' and 'Prices shown are “from” rates per person on a quad-sharing basis.')
- Payment safety is explained well: no card payments, pay only into listed accounts, copy buttons for account details. (Booking step 3 on the local copy: 'MavensFLY receives payments only in the accounts listed on this page. We never change bank details over a call or message.' and 12 Copy buttons.)
- The booking form asks for very little to start: no account, no name, two required boxes in step 1. (Playwright, /book/umrah-economy-15 step 1: Package (pre-set), Number of travelers (pre-set to 2), Email (optional), WhatsApp number (required).)
- The visa application lets people submit without paying first and send documents on WhatsApp. (Playwright, /apply-visa/uae step 3: 'Decide with our team (recommended)' is pre-selected; step 2 has 'Send documents on WhatsApp instead'.)
- The trip planner is a well-made lead form: tap-only choices, then name and number, saved with every answer. (Local run with the site's test hook: one 'inquiries' record with name, phone, formAnswers (type, month, duration, adults, children, origin, budget) and generate_lead fired (agents/15/t07_plan.cjs).)
- Lead source capture is already built: advert click IDs, UTM tags and referrer are stored for 30 days and stamped on saved enquiries. (assets/js/mf-attribution.js; in the local planner run the saved record carried attribution with landingPath '/plan'.)

Could not check: Conversion rates, visitor numbers, traffic sources and drop-off per step: no Google Analytics, Search Console, Ads or Clarity access, and the site collects none of it today; Behaviour on the live site after a real submit: nothing was clicked or submitted on the live site; live behaviour is inferred from code that evidence/LIVE.md shows is identical to the checkout; Whether the live database rules and server match this repository, whether staff are alerted to new web bookings and enquiries, and how fast they reply on WhatsApp and phone; Whether a booking reference can be found on the live Track page (the fix exists in this repository's server code; its deployment was not checked); Real phones: tests used Chromium phone emulation only; iPhone Safari, in-app browsers and the hand-off to the WhatsApp app were not tested; Real customers' photo sizes and network speeds

### Agent 16 — Mobile & Responsive

As pages load, the site is sound on phones: none of the 168 pages scrolls sideways at any of 13 screen sizes from 320 px to tablet, body text is 16.5 px, the main buttons and fields are 48 px or more, and nothing jumps while loading. The faults are in what happens after a tap. The most important new finding is that on most phone screens the 'Continue on WhatsApp' button in the Enquire panel — on every page — opens below the edge of the screen (A16-01). A phone held sideways loses part of the menu and nearly half the screen (A16-02, A16-03), every form field is 15 px, the size at which iPhones zoom in (A16-04), and more than half of the tappable items are smaller than a fingertip (A16-06). Colleagues have already documented the booking form growing wider than the screen from step 2 (A03-13) and the 600 KB upload limit (A03-08); those remain the biggest mobile blockers and are not repeated here.

Reported 16 issues. Not yet re-checked by a skeptic. Full report: `docs/enterprise-audit/agents/16-mobile.md`.

Skeptic's view of this report: Draft in progress.

Working well, keep it:
- No page scrolls sideways when it loads, at any phone or tablet size tested. Keep the current container and grid rules. (widths.json: 168 pages x 13 screen sizes, 0 pages with horizontal overflow and 0 load errors; evidence/SWEEP.md 'Horizontal overflow at mobile width (0 pages)'.)
- Main controls are finger-sized: menu button 48x48, bottom-bar items 56 px high, Enquire button 60 px, every button and form field at least 48 px, Copy buttons 72x44. (widths.json tap-target list at 360 px; site.css lines 40 (.btn min-height 48px), 61 (.burger 48x48), 186 (.tabbar a min-height 56px).)
- Body text is large and headings scale with the screen. Body 16.5 px, headings 34-36 px on phones. (site.css line 27 (body font-size 16.5px) and lines 33-34 (clamp on h1 and h2).)
- Nothing jumps while a page loads on a phone. (evidence/SWEEP.md: 'Layout shift' column is 0 on all 168 pages at 390 px.)
- The right keyboards open: phone boxes are type=tel, email boxes type=email, dates use the phone's own date picker, and the Enquire panel uses the phone's native pickers. (widths.json 'controls' list: 29 tel, 23 email and 10 date fields; three native selects in the panel.)
- The bottom bar and panels keep clear of the iPhone home indicator. (site.css lines 184, 196, 227, 335 use env(safe-area-inset-bottom); in emulation the bar grows from 69 to 103 px with a 34 px inset (safearea.cjs).)
- The page behind an open panel does not scroll, and the menu works at every upright phone size. (interact.json: background scroll 0 px at all 12 sizes; all 7 menu links reachable at 320x568 to 430x932 and 768x1024.)
- No feature depends on hovering, pinch-zoom is not blocked, and movement is switched off for visitors who ask their phone to reduce motion. (site.css lines 44, 110, 519 (lift effects only inside '@media (hover:hover)'); viewport tag has no maximum-scale or user-scalable=no (index.html line 5); site.css line 262 (prefers-reduced-motion).)

Could not check: Real devices: nothing was tested on a physical Android phone or iPhone. On-screen keyboard overlap, camera capture on upload, iPhone Safari zoom-on-focus, and the actual home-screen install could not ; The real visible height of the browser on customers' phones (screen height minus address bar and system bars) — measured at assumed heights of 640-800 px, not on devices; Which phones, screen sizes and orientations MavensFLY's own visitors use: no Google Analytics, Search Console or Clarity data is connected; Mobile loading speed, image weight and data use on slow networks: left to the performance specialist (evidence/LIGHTHOUSE.md); Colour contrast and screen-reader behaviour on phones: left to the accessibility specialist; The staff console (admin app) on phones: outside this charter

### Agent 17 — Security & Reliability

Reading customer data from outside is well protected: the database rules are careful, the Track page gives away nothing personal, and no secret is published. The weak side is everything a stranger can write and what happens when things fail. The public site sends none of the standard browser-protection headers (a tested set is ready to deploy), the staff sign-in page has lost its headers through one line of server config, and a stranger can create records that the server treats as staff instructions. The forms say 'received' when the database is slow, refused or over quota, staff cannot open PDF receipts, and the privacy page promises more than the system does with passports and receipts.

Reported 13 issues. Skeptic: 3 confirmed, 7 corrected, 3 relabelled, 0 refuted, 3 added. Full report: `docs/enterprise-audit/agents/17-security.md`.

Skeptic's view of this report: A careful, honest report: every factual claim I re-checked at source held, including the live headers, the nginx inheritance fault, the failure scenarios (re-run locally) and the dependency audit, and the specialist says plainly what was not tested. Its weaknesses are severity and fixes. Four of six Highs are Medium on the brief's scale (missing headers on both hosts, PDF receipts, the privacy page), and several recommended fixes would break working behaviour as written: switching off Email/Password sign-in would lock all staff out because the console has no Google sign-in, a plain copy of the Firebase files would stop every form saving, the example database rule would refuse staff-created records, and one proposed customer sentence is untrue. The free-plan quota is stated as fact although the repository contradicts itself. The main thing to fix is the sign-in assumption, and the report missed two tracker problems: a phone number alone reveals a customer's hotel, price and flight dates, and a stranger can write a false 'cancelled' status that the Track page will show.

Working well, keep it:
- Customer data cannot be read by outsiders through the database rules: bookings, enquiries, payments and document scans are readable only by staff with the right permission, or by the customer's own verified login. (firestore.rules lines 848-884 and 967-975; passports gated on bookings.view (line 881) with a comment explaining why not every staff account.)
- Staff identity needs a verified email, so nobody can register a staff address with a made-up password and get in. (firestore.rules lines 9-28 (verifiedEmail) and the 1 October 2026 commits to that file.)
- The Track page was designed with privacy in mind: the reply is an allow-list with no name, phone or email; 'not found' and 'found' look the same to a prober; lookups are limited per address; staff-only listing. (functions/track.js lines 36-56 and 100-110; server/app.js lines 621-648.)
- The Track page shows server data as text, never as HTML, so a record cannot inject a script into a customer's browser. (assets/js/mf-track.js escapes every value (esc() at lines 129-171); my local test rendered a record containing markup as plain text (scratchpad/agents/17/out/track-renders-record-text.png).)
- The console draws uploaded files as pictures inside the app, so a hostile 'document' cannot run code in a staff browser. (lib/features/admin/admin_leads.dart lines 1243 and 1580 and booking_documents_panel.dart line 314 use Image.memory.)
- No secret is published by the site. The files that look like config hold only the public web settings; build files and documents are kept out of the image. (evidence/LIVE.md 'Paths that should not exist': /.env, /.git/HEAD, /Dockerfile, /README.md, /package.json all 404; .dockerignore excludes *.md and verify/.)
- The pages are clean for a strict content policy: one inline script, no inline event handlers, no javascript: links, no forms posting elsewhere. (My scan of all 174 HTML files: 168 identical Tag Manager snippets, 0 on*= handlers, 0 javascript: links, 0 form actions.)
- The site forces the secure address: http and www both redirect in one step to https://mavensflytravel.com. (evidence/LIVE.md 'Host and protocol variants'.)

Could not check: The database rules that are actually live: I read the file in the repository only. Publishing has been failing since 2 October (A05-10), so the live rules may differ. Needs a look in the Firebase cons; Any test against the live site, the live database or the staff console sign-in: not allowed, and not done.; Firebase project settings: App Check, API key restrictions, authorised domains, sign-in methods, database region, plan and backups. Needs Firebase and Google Cloud access.; Cloudflare settings (SSL mode, firewall and rate-limit rules, HSTS, Always Online) and the Coolify server (proxy set-up, firewall, who has access, disk, memory). No dashboard access.; Whether the server accepts traffic that bypasses Cloudflare. Finding out would mean contacting the server address directly, which I did not do.; The Google Sheets scripts as deployed, and whether a cell beginning with '=' typed into a public form is treated as a formula. Not tested.

### Agent 18 — Analytics, Tracking & MarTech

Today the owner cannot see where leads come from or what they are worth. Tag Manager is on every page, but its container (GTM-55QKTLFW) is empty, so no Google Analytics, ad or pixel tag is collecting; the only visitor count is Cloudflare's basic report. WhatsApp and phone taps, the main way customers enquire, are recorded nowhere; the Umrah visa form confirms an application that is never sent; most enquiry forms never reach the staff console; and bookings are saved without a source. The good news is that the hard parts already exist (Tag Manager installed once per page, two clean events that fire only after a real save, a lead-source stamp, and Source and Campaign money tables in the staff console): they need connecting and a handful of code faults fixed, not a rebuild.

Reported 17 issues. Skeptic: 11 confirmed, 6 corrected, 0 relabelled, 0 refuted, 1 added. Full report: `docs/enterprise-audit/agents/18-analytics.md`.

Skeptic's view of this report: This is a reliable report: every one of the 17 issues stands, and I reproduced each High and Critical finding myself on the local copy, in the code, in the public container or with the Dart SDK. No figure, id, credential or indexing claim is invented, lab numbers are labelled as lab numbers, and what could not be seen is said plainly. Six issues need a correction rather than a change of verdict; the one that matters is A18-07, whose website fix as worded (store the time as text) would break the 30-day first-touch rule it sits beside. The gap worth closing before any tag is published is A18-91: the report advises leaving GA4 Enhanced measurement on, which would send the names and phone numbers held in the form-built WhatsApp links to Google.

Working well, keep it:
- Tag Manager is installed correctly: once per page, high in the head, on all 168 pages including the 404 page, with the noscript fallback; the 6 redirect stubs are left out. (grep: 'gtm.start' appears exactly once in 168 files (always line 15) and zero times in the 6 stubs; index.html line 19 and 404.html line 19.)
- Conversion events fire only after the database confirms the save, so there are no phantom conversions. (mf-booking.js line 185, mf-visa.js line 164, mf-plan.js line 103 and mf-enquiry.js line 77 all sit inside the success branch of the write; local tests E1 to E3 show one event per saved record.)
- Analytics can never break a booking: the wrapper swallows every error and stays silent when Tag Manager is blocked. (assets/js/mf-analytics.js lines 21 to 31 (try/catch around the push); local tests ran with googletagmanager.com blocked and every flow completed.)
- Nothing is double-counted on the public site today: one container load per page, no second Google snippet, no hard-coded pixel. (Charter grep over all HTML and JS found no gtag.js loader, no G- or AW- id, no fbq, ttq, Clarity or Hotjar code; one GTM id only (GTM-55QKTLFW), and its snippet appears exactly once per page.)
- The staff console already has the report the owner needs: Source performance and Campaign performance tables with won, average and pipeline rupees, plus a per-lead source panel and a central leads sheet with Source and Campaign columns. (lib/features/admin/admin_crm_insights.dart lines 125 and 128; lib/features/admin/marketing_perf.dart; functions/central-leads.js line 123.)
- The lead-source design is sound and privacy-light: first touch, 30-day window, referring host only, click ids recognised for Google, Meta, TikTok, Microsoft and LinkedIn. It works when the visit starts on the home page. (Local test T2: ?gclid= gives 'google-ads', ?fbclid= gives 'meta-ads', ?utm_source=whatsapp gives 'whatsapp' with the campaign name kept.)
- Server redirects keep campaign tags: http to https, www to the bare domain, and the six old addresses all preserve the query string. (evidence/LIVE.md host and protocol variants table; local curl: /umrah?utm_source=test&gclid=abc returns 301 to /umrah-packages?utm_source=test&gclid=abc.)
- A cookieless visitor report (Cloudflare Web Analytics) is already running on the live site. (evidence/lighthouse-raw: the Cloudflare script loaded and reported in all 34 lab runs; live HTML fetched with a browser user agent contains the one extra script line.)

Could not check: Google Analytics, Tag Manager account, Google Ads, Search Console, Business Profile, Bing Webmaster, Microsoft Clarity, Meta and Cloudflare dashboards: access not available, so no received data or set; Whether the production database accepts the bookings and enquiries the live site sends: never tested, because submitting on the live site is forbidden; conclusions about saving come from the code and ; The live staff console (needs a staff login, not attempted): the error in the lead panel is proven on the code with a captured record, not seen on screen; Real visitor numbers, real lead counts and server logs: not available; The production settings document that can hold a Meta Pixel id for the old app (settings/marketing): not read; Advertising campaigns and budgets: out of scope by rule; no change is proposed

### Agent 19 — Competitor & Market Intelligence

MavensFLY is not losing on price: its Economy Umrah (PKR 285,000, 15 days) sits mid-market and its Dubai visa (PKR 27,000) undercuts Trips.pk and Travels Scope. It is losing on proof and detail: all 10 rivals show reviews or a rating and 5 of 9 name the hotel, distance and room price, while MavensFLY shows no review, promises no hotel and hides its visa fees. Its headline promises (Lahore office, price confirmed before you pay, WhatsApp) are the same ones at least six Lahore rivals make; its real differences - request tracking, booking without an account, honest wording, a written instalment plan - are not in the headline. The owner needs to choose one position (five options are given) and supply the facts that prove it; the Ramadan page needs this within weeks.

Reported 14 issues. Skeptic: 5 confirmed, 8 corrected, 1 relabelled, 0 refuted, 2 added. Full report: `docs/enterprise-audit/agents/19-competitors.md`.

Skeptic's view of this report: The report is reliable on the things that matter most: every statement about MavensFLY's own pages that I re-opened is true, every rival figure I traced is in the pages the specialist saved, displayed claims are labelled as unverified, no search volume, ranking or licence is invented, and no advice breaks a hard rule. Its weaknesses are overstatement at the edges and one blind spot. Eight of the fourteen findings needed a factual correction - above all 'the highest VIP price in the survey' (true only for trips of about a week), '14 visa pages show two different prices' (11 do, and the Schengen page is a real contradiction the specialist missed), 'two rivals publish seats left' (none does) and 'bank transfer or cash only' (the company's own quotation offers JazzCash and EasyPaisa) - and the instalment finding was a growth idea labelled as a High defect. The main thing to fix: the 'where MavensFLY is ahead' list and positioning option 1 lean on request tracking, online booking and the instalment plan, all of which colleagues found faulty or unconfirmed (A17-92, A01-05, A01-01, A01-04), so the owner should not headline them until those are closed. Tours and the Umrah visa sold alone were never compared with the market; I added both (A19-91, A19-92) from pages fetched on 3 Dec 2026. Everything rests on one reading of each rival page and a US-based search tool, so treat rival prices as a snapshot, not a survey.

Working well, keep it:
- Request tracking against a reference number, with six named stages. None of the 8 Lahore-sized rivals showed anything like it; only the nationals come close. (site track/index.html line 144 'every request moves through six stages'; rival home and package pages read 2 Dec 2026.)
- Booking in three steps with no account, using the WhatsApp number as the identifier. Rivals stop at a lead form or a WhatsApp button. (Colleagues A01-05 and A05-02 list faults in the flow; the idea is the strength.) (site book/umrah-economy-15/index.html line 131 'Your WhatsApp number is your booking identifier — no account, no password.')
- The payment safety message: no card payments online, and a page asking for card details is not MavensFLY. Only Trips.pk and Muhammad Travels warn customers as plainly. (site travel-agency-in-lahore/index.html line 171 'if a page ever asks for card details, it is not us.'; Trips.pk payment page notice read 2 Dec 2026.)
- Honest wording: photos labelled as representative, no visa guarantee, Hajj page labelled as an explainer. Rivals display '100% Umrah visa success rate' (Pak Tours) and '98% visa success' (Rayan). Keep this restraint. (site ramadan-offer/index.html line 162 'Representative photo — not a MavensFLY group.'; travel-assistant/index.html line 175 'No honest agency can guarantee a visa'.)
- A real street address and a real office photo. Muhammad Travels, the rival closest in message, shows only 'Lahore'. (site index.html line 376 'Our Lahore office — 3rd Floor, City Star Centre, Township.'; Muhammad Travels contact page read 2 Dec 2026.)
- Visa pages with real fee tables, document lists and refusal reasons on 20 country pages. Babaaz, the Lahore visa specialist, showed no prices on the pages read. (site visas/uae/index.html lines 155-162 (fee table and 'Common refusal reasons'); Babaaz visit-visa and Dubai pages read 2 Dec 2026.)
- A competitive Dubai visa price: PKR 27,000 against Trips.pk 50,000 and Travels Scope 40,000+, level with Sastaticket from 26,400. (site visas/uae/index.html line 155; rival visa pages read 2 Dec 2026 (displayed prices, not confirmed).)
- The lightest package page measured: 322 KB and 12 requests in my test (458 KB and 18 requests live in evidence/LIGHTHOUSE.md). Trips.pk's package page needed 44 requests, Hisar's 60, D'Travel's 50. (evidence/LIGHTHOUSE.md line 14; scratch notes/weights.json (one run each at 390 px).)

Could not check: Where anyone ranks on Google in Pakistan: the search tool is US-based and shows which sites appear, not rank. Needs Search Console or a rank tracker set to Pakistan. MavensFLY appeared in none of the ; Search volumes and keyword difficulty: no paid keyword tool.; Google Maps ratings and review counts for MavensFLY and rivals: not reachable; needs the Google Business Profile login and a manual look on a phone.; Whether rivals advertise on Google or Meta: not checked; needs the Meta Ad Library and Google Ads Transparency pages.; Whether any displayed rival price, licence, review count or 'years in business' is true: displayed claims only; nobody was contacted.; How fast rivals reply on WhatsApp: contacting them is not allowed; needs a mystery-shopper test by the owner.

### Agent QC — Chief Auditor QC: functional flow testing

I ran 62 scripted checks of every menu, panel, form and wizard on the local copy at phone (390 px) and desktop (1440 px) width, and simulated the 'saved' path with the site's own test hook, without touching the live site. The basics are sound: no broken link on 168 pages, no script errors, menus, filters, accordions, the planner and the Track messages all work. The serious failures are all at the moment of sending a booking: files of the wrong kind are ticked and then thrown away or saved empty, a stalled connection leaves 'Booking received!' on screen for good with nothing saved, and the 228 'Copy' buttons for bank details on the 19 visa application pages do nothing. Colleagues had already found most other failures; the test matrix lists each one with its issue number.

Reported 9 issues. Skeptic: 6 confirmed, 1 corrected, 2 relabelled, 0 refuted, 4 added. Full report: `docs/enterprise-audit/agents/QC-functional-flows.md`.

Skeptic's view of this report: This is a reliable report: I re-ran every failure myself on the local copy and all nine issues reproduced, with citations that match the source and no invented figures, no claims about Google, and no advice that breaks a hard rule. Its limits are stated honestly: the saved path was simulated through the site's own test hook, never the real database. Two labels were too strong (the wrong-file-type issue is Medium, not High, because how often it happens was not measured and the pickers already filter; the Track link idea is Low), and the test-pack recommendation must add its tests folder to .dockerignore or the scripts would be published, and must not offer a live test submit under approval 'none'. Two small failures were missed and are added: the visa form confirms a receipt it discarded, and Enter does nothing in the booking and visa forms.

Working well, keep it:
- No broken internal link anywhere, and unknown addresses return a real 'not found' (t02_sweep.cjs: 129 link targets rendered across 168 pages, 0 broken. /book/does-not-exist, /apply-visa/italy, /news/anything and /services/nope all return 404 with the site's own page, whose 9 interna)
- No script errors on any page (All 168 pages opened at 390 px: 0 page errors (out/t02_sweep.json); evidence/SWEEP.md lists one console line only, the 404 page reporting its own 404 status. The 'failed to load' lines in my logs are )
- Phone menu, bottom bar and both panels open and close reliably (t01_chrome.cjs: menu closes by button, Escape and link; enquiry panel closes by backdrop, drag, Close and Escape and locks the page behind it; bottom-bar targets are 75 x 56 px and highlight the curre)
- Booking form validation that exists is clear and on screen (Empty step 1 shows both messages inside the visible screen at both widths (out/t07_booking_sim.json, emptySubmit). The 600 KB limit is exact: 614,400 bytes accepted, 614,401 refused. 'Send documents o)
- Bank-detail Copy buttons work on the booking pages and the Umrah visa page (t14_copy.cjs: on /book/umrah-executive-10 and /visas/saudi-arabia-umrah the account number reached the clipboard and the button changed to 'Copied' at both widths.)
- When the save succeeds it writes exactly what the staff console expects (Simulated save (out/t07_booking_sim.json): one booking record with package, phone, travellers 2, total PKR 570,000, status 'paymentReview', then one record per document with its title and file name; t)
- A double tap on Submit cannot create two bookings (t07_booking_sim.cjs double-click test: one result screen; main.js replaces the form with the result at once (line 415) and mf-booking.js disables the button while saving (line 146).)
- Track gives a different, plain message for each outcome and never shows a made-up status (t11_rest.cjs with faked server answers: 'No request found…', 'Too many lookups…', 'Tracking is unavailable right now…', each with a WhatsApp button; a found request draws the 6-stage timeline. The loo)

Could not check: A real save into the database, and what the staff console shows afterwards: not allowed on the live site and no staging site exists. Test on staging with the list in AQC-07.; Whether a new booking or visa reference is found by Track (A03-28): the mirroring code exists in this repository but I could not confirm it runs on the live server. Test on staging, or the owner check; The live Track service itself: the local copy blocks it; I used faked answers. One real lookup with a reference the owner supplies would confirm it.; Real phones: iPhone and Android file pickers, camera capture, HEIC photos, WhatsApp opening with the prepared message, Android Back button, 'Add to Home screen'. Needs two real handsets on staging.; Database rules and size limits with real 600 KB files, and behaviour on a real slow or dropping mobile connection (simulated only).; Tablet width (768 px) and landscape phones: not part of this charter; see the sweep evidence.

## Questions only the owner can answer

- (Business Strategy & Model) Which registrations do you hold, with numbers: company registration (SECP), Punjab travel-agency (DTS) licence, IATA? Are you on the Ministry's approved Umrah operator list, or which approved operator files your Umrah visas and hotel contracts?
- (Business Strategy & Model) Are 'since 2014', '10+ years', '10K+ happy travellers', '25+ destinations' and '24/7' accurate, and can you show evidence for each?
- (Business Strategy & Model) Ramadan instalment offer: what are the real terms — last enrolment date, payment dates, must the balance be paid before tickets are issued, what happens if a customer stops paying? Is the price really the same for 3-, 4- and 5-star? How many seats are there?
- (Business Strategy & Model) Has any customer said they applied or paid for an Umrah visa on the website and heard nothing? (This checks the damage from issue A01-01.)
- (Business Strategy & Model) Do customers really pay into the two personal accounts, and do you want them shown on the website?
- (Business Strategy & Model) What is truly included in each Umrah tier — meals, hotel class and distance, transport, a coordinator?
- (Business Strategy & Model) What is your real refund and cancellation practice, and who handles complaints?
- (Business Strategy & Model) Roughly how many enquiries a week come by WhatsApp, phone and walk-in today? Who answers the WhatsApp number, how many people, during which hours? Is it WhatsApp Business?
- (Business Strategy & Model) Which service lines earn the most profit — Umrah packages, visas, tickets or tours? What share of enquiries becomes a booking, and what is a typical booking worth? (Needed to rank the growth work.)
- (Business Strategy & Model) Which visa countries do you actually process? The site carries two different lists. Are the published visa fees current?
- (Business Strategy & Model) Do you run fixed group departures (date, airline, seats)? May they be published?
- (Business Strategy & Model) Do you want Hajj as a product through a licensed organiser, or only as information and a waiting list? Was the private-scheme deadline 20 or 30 November?
- (Business Strategy & Model) Do you serve Pakistanis living abroad (the planner offers UK, USA / Canada and the Gulf as departure points) and companies on credit?
- (Business Strategy & Model) Are WhatsApp enquiries typed into the console today? Does anyone use the console's Packages and Leads screens daily?
- (Business Strategy & Model) Do you advertise on Google, Facebook / Instagram or TikTok at the moment, and how much a month?
- (Business Strategy & Model) Who can change the website today, and how long does a price change take from decision to live?
- (Branding & Corporate Identity) How do you want the name written in text: 'MavensFLY', 'MavensFly' or 'Mavens FLY'? (I recommend 'MavensFLY Travel & Tours'.)
- (Branding & Corporate Identity) What is the exact company name on your registration certificate, letter for letter? Is it a single-member company (SMC)? What is the registration number?
- (Branding & Corporate Identity) What does 'Government Registered' refer to: company registration, a tourist-services (DTS) licence, or both? Can you send a photo of each certificate?
- (Branding & Corporate Identity) Are the two mobile numbers printed on quotations current company lines? Who answers each? Should customers see them, or only +92 325 7359610?
- (Branding & Corporate Identity) Do you accept JazzCash or EasyPaisa? The quotation says yes; the website says bank transfer or cash only.
- (Branding & Corporate Identity) Which one email address should customers see? The console already uses an address on your own domain.
- (Branding & Corporate Identity) Do you have the original logo file from your designer (AI, SVG, EPS or PDF)?
- (Branding & Corporate Identity) Is 'Where Devotion Meets Destination' still the tagline you want, and should customers see it?
- (Branding & Corporate Identity) In one line, what do you sell, in order of importance? (Umrah, visas, tours, air tickets, Hajj, hotels.)
- (Branding & Corporate Identity) Are you willing to have your photograph, and your staff's first names and photographs, on the About page?
- (Branding & Corporate Identity) Does the Facebook page have a username? What are the exact names on your Facebook, Instagram, TikTok and WhatsApp Business profiles today?
- (UI/UX) Do you want customers to pay before your team has confirmed the price? The package booking form requires a bank receipt (or a promise to pay cash in Lahore) to submit. Should it become 'reserve now, we confirm, then you pay', as the visa form already does?
- (UI/UX) Do you want people to apply for visas online at all? Nineteen working application forms exist but nothing links to them. Or should every visa enquiry start on WhatsApp?
- (UI/UX) Has any customer said they applied for an Umrah visa on the website and heard nothing back? That form has never delivered an application.
- (UI/UX) Is a customer account (sign in) planned? If not, the /account page should be removed.
- (UI/UX) What are the office opening hours, and do you have a Google Maps pin for the Township office that the site can link to?
- (UI/UX) Do you have real customer reviews you are allowed to show (Google reviews, WhatsApp messages with permission)? Until then the Reviews page should be hidden.
- (UI/UX) Which services bring most of your income, in order? This decides the order of the menu and the bottom bar (the proposal assumes Umrah, visas, tours).
- (UI/UX) Do customers actually use 'Track'? It has five places in the menus today.
- (UI/UX) Do customers ask for the site in Urdu? Do overseas relatives (UK, Gulf, USA) often book or pay for family in Pakistan?
- (UI/UX) Does anyone use 'Install the app'? It occupies one of seven places in the phone menu.
- (UI/UX) Should tours be bookable online like Umrah packages, or stay WhatsApp-only as they are now?
- (UI/UX) Are 'Government Registered', '24/7 human support' and 'Secure checkout' statements you can stand behind exactly as written? They appear inside the booking and visa forms.
- (Creative Director & Visual Design) Do you have your own photographs: the office, your staff, groups you have taken, the hotels you actually use? Can you take the six office photos listed in A04-07?
- (Creative Director & Visual Design) Are the brand colours fixed to navy and blue only, or may we show you one mock-up with a single warm accent (A04-19)?
- (Creative Director & Visual Design) For WhatsApp buttons, do you prefer bright green with dark text or deep green with white text (A04-13)? We will show both.
- (Creative Director & Visual Design) Is there a logo file in vector form (SVG, AI or PDF) and any brand guideline document?
- (Creative Director & Visual Design) Which hotels in Makkah and Madinah do you use for each package, and may we show their names and photos on the package pages?
- (Creative Director & Visual Design) Is there a photography budget for licensed images (about 40), or should we work only with free-licence photos and your own?
- (Creative Director & Visual Design) Which three pages should be mocked up first for your approval? I suggest the home page, the Umrah packages page and one package page, each at phone and desktop size.
- (Technical Architecture & System) Where is the tool that generated the 174 pages (code comments call the folder 'production-build'), and the notes it mentions (cutover runbook, wiring report, staging plan)? Who has them?
- (Technical Architecture & System) Has any customer quoted an MF-REQ reference that staff could not find, or said they applied for an Umrah visa on the website and heard nothing? That would be the visa form in A05-01.
- (Technical Architecture & System) Do staff still change prices, bank accounts, visas, news or required documents in the staff console expecting the website to change?
- (Technical Architecture & System) Are the different Economy prices on the Faisalabad, Multan and Peshawar pages (PKR 295,000 to 298,000) intended, when the package and booking pages say PKR 285,000?
- (Technical Architecture & System) Is the Firebase project on the free (Spark) plan? Is there any backup of the database, and has a restore ever been tried?
- (Technical Architecture & System) Does Coolify publish the public site automatically on every push to main? Is the old staging application still running anywhere?
- (Technical Architecture & System) Roughly how many online bookings, visa applications and trip plans arrive per day in a busy week? (This decides how urgent the reference-number and storage issues are.)
- (Technical Architecture & System) Should a press on a WhatsApp button be recorded in the staff console as a lead, or only completed forms?
- (Technical Architecture & System) May the old copies of the site (mavensfly.web.app, mavensfly.firebaseapp.com and the public pages on admin.mavensflytravel.com) be redirected to mavensflytravel.com?
- (Technical Architecture & System) Who can push to the main branch of each repository, and is there a second person who can publish or roll back if that person is away?
- (Technical Architecture & System) Do you use any outside uptime-monitoring service today?
- (Pre-rendering, SSR & Frontend Performance) Can you open Cloudflare -> Analytics & Logs -> Web Analytics -> Core Web Vitals for mavensflytravel.com and share the LCP, INP and CLS figures for Pakistan on mobile (last 30 days)? That is the only real-visitor speed data.
- (Pre-rendering, SSR & Frontend Performance) Where is the Coolify server hosted (provider and city)? It decides how much caching pages at Cloudflare would help Pakistani visitors.
- (Pre-rendering, SSR & Frontend Performance) If pages were cached at Cloudflare, is it acceptable for a price change to take up to an hour to appear, or must every deploy show instantly (then we add an automatic purge)?
- (Pre-rendering, SSR & Frontend Performance) Do you have the logo as a vector file (SVG, AI or PDF) from the designer?
- (Pre-rendering, SSR & Frontend Performance) Do you have the original high-resolution photos, especially the Kaaba banner (Pexels photo 34246980) and the office photo?
- (Pre-rendering, SSR & Frontend Performance) Should the three Umrah cards on /umrah-packages show a "Book now" button? It is in the page file but the script removes it.
- (Pre-rendering, SSR & Frontend Performance) Should enquiries from the hotel, flight, group-ticket and transport forms be saved for the sales desk, as the code intends, or stay WhatsApp-only?
- (Technical SEO) May the footer carry more links (Hajj, tours, flights, hotels, transport, group tickets, guides, destinations, about, the four policy pages, city pages)? Today the menu and footer reach only 7 pages. This is a visible change, so it needs your approval of a screenshot first.
- (Technical SEO) Do you want customers to use the online visa application pages (/apply-visa/...) and the sign-in page (/account)? No page links to them today. If yes, each country page should link to its form; if no, they can be retired.
- (Technical SEO) Cambodia, Oman, Sri Lanka and Vietnam have an application form page but no information page, and are not on the visa list. Do you sell these four visas?
- (Technical SEO) The 'All services & rates' page (/services) and its 8 short sub-pages cover the same subjects as your main pages. May the 8 sub-pages be redirected to the main pages, keeping /services as one overview page?
- (Technical SEO) Do you have reviews and news items ready to publish? /reviews says 'No reviews published yet' and /news says 'No announcements yet'. Until there is content they should be kept out of Google.
- (Technical SEO) Is mavensfly.web.app still needed as a test address? It still shows a 2 October 2026 copy of the old app to anyone, including Google. Who holds the Firebase login needed to redirect it?
- (Technical SEO) Was the address /saudi-airline-promo-2026 printed, advertised or shared (QR codes, posts, ads)? It now shows 'Page not found'. Which page should it lead to today: flights, group tickets or Umrah packages?
- (Technical SEO) Who has access to Google Search Console and Bing Webmaster Tools for mavensflytravel.com? Access is needed to see which old addresses Google still asks for, to confirm what is indexed after the November rebuild, and to resubmit the sitemap once it is corrected.
- (Technical SEO) The 12 'Travel agency in <city>' pages describe service by WhatsApp from Lahore. Please confirm there is no branch or representative office in any of those cities, so the hidden data can say 'serves this city' instead of looking like a local branch.
- (On-page SEO & Keyword Strategy) Which prices on the site still hold for travel in 2027 (Umrah PKR 285,000 / 425,000 / 695,000; city prices; tour prices; visa fees)? The year in 37 titles should only change once you confirm.
- (On-page SEO & Keyword Strategy) Do you sell 21-day or 28-day Umrah packages outside the Ramadan offer? If yes, at what price? If no, the 21-day page should be removed.
- (On-page SEO & Keyword Strategy) Hajj: do you arrange Hajj through a licensed Hajj Group Organiser, or only advise? What can someone who missed the 2027 deadlines still do?
- (On-page SEO & Keyword Strategy) Is the Ramadan installment offer still open for Ramadan 2027, and on what payment dates? Is PKR 550,000 really the price for 3-star, 4-star and 5-star alike?
- (On-page SEO & Keyword Strategy) Are you content to remove the 11 "Travel agency in <city>" pages for cities with no office and keep the "Umrah packages from <city>" pages, or do you prefer to keep them reworded as "serving <city> from Lahore"?
- (On-page SEO & Keyword Strategy) Are the monthly group departures from each city, mentioned on the city pages, real and current? If so, can you supply the dates so they can be published?
- (On-page SEO & Keyword Strategy) For each UAE/Dubai visa type, which fee is correct: the table (30-day single entry PKR 27,000) or the range printed beside it (PKR 20,000–32,000)? The same question applies to the Schengen pages (PKR 42,000 on one, "approx. PKR 28,000+" on others).
- (On-page SEO & Keyword Strategy) What is the current rule you tell women about travelling for Umrah without a mahram? Two pages say different things.
- (On-page SEO & Keyword Strategy) Do you really offer visas for Oman, Sri Lanka, Vietnam and Cambodia (forms exist) — and should the Visas page say 19 countries or more?
- (On-page SEO & Keyword Strategy) Which spelling is the brand: MavensFLY, MavensFly or Mavens Fly? It should be one everywhere.
- (On-page SEO & Keyword Strategy) What registration or licence numbers can be printed beside "Government Registered" (company registration, tourism department, IATA, Ministry of Religious Affairs)?
- (On-page SEO & Keyword Strategy) Have you approved the final wording of the refund, payment, privacy and terms pages? They currently tell customers the wording is a placeholder.
- (On-page SEO & Keyword Strategy) Can you connect Google Search Console and share the last three months of queries and pages? Nothing should be redirected until we see which addresses already get clicks.
- (On-page SEO & Keyword Strategy) Do you have your own photos of groups, hotels or the destinations you sell that can replace the stock photos?
- (Answer Engine Optimization) Mahram: what does your office tell a woman under 45 today who wants to go for Umrah without a mahram, and when did you last check the rule?
- (Answer Engine Optimization) Umrah visa: after the visa is issued, how many days does the pilgrim have to enter Saudi Arabia, and how long can they stay? What exactly do the 14-day, 30-day and 90-day fees (PKR 32,000 / 38,000 / 55,000) buy?
- (Answer Engine Optimization) Vaccination: what proof are airlines asking your Umrah customers for at Lahore, Karachi and Islamabad this month (which vaccines, which certificate, how long before travel)?
- (Answer Engine Optimization) Season: what are the last dates to get a visa, to enter and to leave for Umrah this season, as your suppliers have told you?
- (Answer Engine Optimization) Ramadan 2027: can a customer still book in December, and for which of the three ten-day periods?
- (Answer Engine Optimization) Tiers: for Economy, Executive and VIP, what hotel distance from the Haram, hotel class and meals are you willing to state in a public comparison table?
- (Answer Engine Optimization) Visa fees: is the fee table on each visa page the current price? (The question-and-answer block on 11 pages gives a different range.)
- (Answer Engine Optimization) On what date were the Umrah package prices last reviewed, and who will update the 'Prices checked on' date in future?
- (Answer Engine Optimization) Is there a registration or licence number customers can check? An answer to 'Is MavensFLY registered?' needs one.
- (Generative Engine Optimization) What is the exact registered name on the company certificate, which body registered it, and what is the number? May it be published?
- (Generative Engine Optimization) Does the company hold a Punjab tourist-services (DTS) licence or any other travel licence? If yes, what is the number and under what exact name and address is it listed?
- (Generative Engine Optimization) In which year did the business actually start: 2014 as the About page says, or 2022 as the job-board profile says?
- (Generative Engine Optimization) Who should be named as the author or checker of the guides? Is the founder willing to be named with a photograph and two lines about his experience? Is any staff member?
- (Generative Engine Optimization) Who on the team will check the rule pages against the official sources, and how often (monthly is enough)?
- (Generative Engine Optimization) Who sets the prices, and can that person confirm a 'prices checked on' date on the first working day of each month?
- (Generative Engine Optimization) Does the company sell Hajj packages or only advise on Hajj? The About page and the Hajj page disagree.
- (Generative Engine Optimization) Do you want AI companies to be able to learn from the website's text (which helps assistants know the company), or to keep it out of AI training? robots.txt currently blocks Meta and Common Crawl.
- (Generative Engine Optimization) Do the Facebook, Instagram and TikTok profiles and the Google profile show the same name, address and phone as the website? Please send a screenshot of each.
- (Generative Engine Optimization) Will you run the eight-question AI check on your own phone and send the screenshots (A10-11)?
- (AIO & AI Search Readiness) In Cloudflare, what are the AI bot settings today (Search, Agent, Training), and is the managed robots.txt switch off? Two screenshots are enough (A11-03).
- (AIO & AI Search Readiness) Do you want your pages used to train AI models (Meta, Apple, Amazon, Common Crawl are blocked today; OpenAI, Anthropic and Google are allowed)? A10-07 sets out the choice; either answer is fine, but it should be one decision.
- (AIO & AI Search Readiness) Do you want llms.txt back at all? My advice is last or never; if yes, without prices and with the Ramadan dates corrected (A11-04).
- (AIO & AI Search Readiness) Are the visa fees printed on the 20 country pages current, and may they be shown together in one table on /visas (A11-07)?
- (AIO & AI Search Readiness) Will you set up Bing Webmaster Tools (about 10 minutes, by import from Search Console) so AI citations can be counted (A11-06)?
- (Google Search & Indexing) Can you sign in to Google Search Console with the business Google account, and is 'mavensflytravel.com' listed there? If not, who set it up?
- (Google Search & Indexing) Does anyone else (a developer, an agency, a former employee) have access to that Search Console property? Step 2 of the checklist shows the list.
- (Google Search & Indexing) Was Bing Webmaster Tools ever set up?
- (Google Search & Indexing) Is mavensfly.web.app still needed for anything, or can it be redirected to the real site this week?
- (Google Search & Indexing) Who should be named on the visa and Umrah advice pages as the person who checks them, and how often can they be re-checked?
- (Google Search & Indexing) Do you want 'Track your booking' to appear in Google results, or should it be a page customers reach only from the site?
- (Google Search & Indexing) Did the previous website have pages that brought enquiries (for example the free-Umrah page)? Those old addresses should be redirected rather than left as 'not found'.
- (Local SEO & Google Business) What is the exact registered company name on your SECP certificate (the bank accounts say 'Mavens Fly Travel And Tours (SMC-Private)'), and what exact name is on your office signboard and on your Google profile?
- (Local SEO & Google Business) Is the Google Business Profile live and verified today? Which Google account owns it, how many reviews does it have, and what name, category, hours and description does it show? Please send screenshots or add a manager.
- (Local SEO & Google Business) What are the real office days and hours? Can customers walk in, or only come by appointment? Is a person really available on WhatsApp 24 hours a day?
- (Local SEO & Google Business) Is your building the one others call 'City Star Shopping Centre' or 'City Star Shopping Mall' on Peco Road / Model Town Link Road? What does Google Maps call it, what are the nearest landmarks, and where do visitors park?
- (Local SEO & Google Business) In which year did the business start: 2014 (the About page) or 2022 (your job-board profile)?
- (Local SEO & Google Business) City pages: do you really run monthly group departures with a group leader from Karachi, Islamabad, Multan and Peshawar? Who collects documents locally in Karachi and Multan? Is there a Pashto-speaking member of staff? Is PKR 285,000 really available with a flight from Quetta?
- (Local SEO & Google Business) Are you content to merge the eleven 'travel agency in <city>' pages into the 'Umrah packages from <city>' pages and keep only the Lahore one?
- (Local SEO & Google Business) Do you have a business email address to publish? Should the Facebook, Instagram and TikTok pages be linked from the website, and does the Facebook page have a username?
- (Local SEO & Google Business) Does the free-Umrah-for-widows programme from the old website still exist? Its old page now shows 'Page not found'.
- (Local SEO & Google Business) Do you hold a DTS licence number or another registration number that can be shown on the Google profile and the site?
- (Local SEO & Google Business) Have Bing Places, Apple Business Connect or any directory listing been created already, and under which name?
- (Local SEO & Google Business) Can you supply 6–10 real photos: the building from the road, the entrance and signboard, the reception desk, the team, and real groups (with their permission)?
- (Content Strategy & Copywriting) Are PKR 285,000, 425,000 and 695,000 today's from-prices? On what date were they last checked?
- (Content Strategy & Copywriting) What separates the 14-day, 30-day and 90-day Umrah visa (PKR 32,000 / 38,000 / 55,000)? Which one does a normal 15-day pilgrim need?
- (Content Strategy & Copywriting) UK visa: gov.uk now lists GBP 135 (6 months) and GBP 506 (2 years). What should the all-in prices of PKR 55,000 and PKR 195,000 become?
- (Content Strategy & Copywriting) On cancellation, how much is the service charge (a fixed sum or a percentage)? How much is the deposit? How is a cash payment refunded, and what is the longest a refund can take?
- (Content Strategy & Copywriting) Ramadan instalment offer: what happens if a customer cancels or misses a payment, and must all six payments be made before travel?
- (Content Strategy & Copywriting) Do you process visas for Oman, Sri Lanka, Vietnam and Cambodia? The site has application forms for them but never lists them.
- (Content Strategy & Copywriting) Is breakfast included in the Economy package? The cost page says yes; the package page says meals are not included unless quoted.
- (Content Strategy & Copywriting) During which hours does the team answer WhatsApp, and how fast in practice? The site promises 'within minutes' and '24/7'.
- (Content Strategy & Copywriting) What is the source for 'Pakistan sends about 2 million pilgrims for Umrah every year'? If there is none, may it be removed?
- (Content Strategy & Copywriting) Which facts about the company can be shown with a document: founding year, registration number and register, number of travellers served?
- (Content Strategy & Copywriting) Who will check prices on the first working day of each month, and who approves new wording before it goes live?
- (Content Strategy & Copywriting) Who can review the religious guidance in the guides before they are expanded?
- (Conversion Rate Optimization) Has any customer quoted an 'MF-REQ' reference for an Umrah visa that staff could not find? The form on the Umrah visa page gives a reference but saves nothing.
- (Conversion Rate Optimization) May the Enquire form ask for the visitor's WhatsApp number, so the enquiry is kept even if they never press Send? The code is waiting for this decision.
- (Conversion Rate Optimization) Should package booking allow 'confirm the price first, pay after', as the visa form does? Today it needs a bank receipt or a cash-at-Lahore choice.
- (Conversion Rate Optimization) Are the /apply-visa application pages meant for the public, or only for links your staff send?
- (Conversion Rate Optimization) Should customers see all four bank accounts, including the two in a personal name, or only the company accounts first?
- (Conversion Rate Optimization) Which registration or licence numbers can be shown on the site, and who issued them?
- (Conversion Rate Optimization) What are the office and phone hours, and who answers WhatsApp at night? The site says '24/7'.
- (Conversion Rate Optimization) Do you have real customer reviews (WhatsApp messages, Google reviews) that customers allow you to publish?
- (Conversion Rate Optimization) Is the Ramadan instalment offer really PKR 550,000 for 3-star, 4-star and 5-star alike?
- (Conversion Rate Optimization) Hajj: has the 30 November 2026 deadline moved, and do you sell Hajj packages? The page says 'no Hajj packages sold here'.
- (Conversion Rate Optimization) How are staff told when a web booking or enquiry arrives, and how quickly do you want them to reply?
- (Conversion Rate Optimization) Who has the login for Google Tag Manager and Google Analytics? Is there a Google Analytics property at all?
- (Conversion Rate Optimization) Do most customers write to you in English, Urdu or Roman Urdu? It affects the ready-made WhatsApp messages.
- (Mobile & Responsive) Do you want the site to keep saying 'Get the MavensFLY app'? If yes, are you willing to spend about a day making it work without a connection (A16-15)? If not, may we rename it 'Add to your home screen' and take it out of the menu (A16-07)?
- (Mobile & Responsive) Can you or a staff member do the 15-minute real-phone check in A16-16 on one Android phone and one iPhone and send four screenshots?
- (Mobile & Responsive) Which phones do your customers mostly use — do you see many iPhones among the people who message you? (It decides how urgent A16-04 and A16-12 are.)
- (Mobile & Responsive) Do customers ever tell you they could not find the WhatsApp button after pressing Enquire? (A16-01.)
- (Mobile & Responsive) May the footer links, the phone number at the top and the bottom-bar labels be made slightly larger (A16-06, A16-09)? We will show before and after screenshots first.
- (Security & Reliability) Who can publish in the Google Tag Manager account, and is 2-step verification on for those Google accounts and for the two owner accounts?
- (Security & Reliability) Does every staff account in the console have its permissions saved, and has anyone who left been disabled?
- (Security & Reliability) How long do you want to keep passport, CNIC and receipt images after a customer has travelled?
- (Security & Reliability) Who exactly should be able to open payment receipts and identity documents?
- (Security & Reliability) Does the business send any email from an @mavensflytravel.com address (quotations, newsletters)? Which service sends it?
- (Security & Reliability) Are customer logins (/account) still wanted? If not, public sign-up can be switched off.
- (Security & Reliability) Is the Firebase project on the free plan, and is any backup of the database being taken? (Also asked in A05-18.)
- (Security & Reliability) Who manages the Coolify server and Cloudflare, and can they confirm the server only accepts traffic from Cloudflare?
- (Security & Reliability) Is 'email the customer on approval' switched on in the console settings?
- (Security & Reliability) Who should be the named contact if a customer or researcher reports a security problem?
- (Analytics, Tracking & MarTech) Does anyone look at Google Analytics today? Which property, and can you give read access to whoever sets this up?
- (Analytics, Tracking & MarTech) Who created the Tag Manager container GTM-55QKTLFW, who can log in to it, and is there an unpublished draft with tags in it?
- (Analytics, Tracking & MarTech) Are any paid adverts running right now (Google, Facebook or Instagram, TikTok)? Which page or WhatsApp number do they open?
- (Analytics, Tracking & MarTech) Reuse the existing Google Analytics property (keeps the history from before 28 November) or start a clean one?
- (Analytics, Tracking & MarTech) Should bookings and visa applications record where the visitor came from? The code marks this as your decision.
- (Analytics, Tracking & MarTech) Should the hotel, flight, group-ticket, transport and contact forms save a lead in the staff console as well as opening WhatsApp? Saved enquiries can notify vendors.
- (Analytics, Tracking & MarTech) Should a WhatsApp tap on a specific offer be saved as an intent lead again, as the old site did, or only counted in analytics?
- (Analytics, Tracking & MarTech) Since 28 November, has any lead in the staff console refused to open or shown a blank or grey box? Trip-planner leads in particular.
- (Analytics, Tracking & MarTech) Will adverts target people in the UK or Europe? That decides whether a consent banner is needed.
- (Analytics, Tracking & MarTech) In the staff console Marketing settings, is a Meta Pixel id or a GTM id saved?
- (Analytics, Tracking & MarTech) How do you count WhatsApp enquiries today: labels, a sheet, or not at all?
- (Competitor & Market Intelligence) Which registrations do you hold (Punjab tourism department licence, company registration, IATA, anything for Umrah)? What are the numbers, and may we publish them?
- (Competitor & Market Intelligence) If you do not file Umrah visas under your own approval, which approved operator files them?
- (Competitor & Market Intelligence) Which hotels do you normally use for Economy, Executive and VIP, and how far is each from the mosque?
- (Competitor & Market Intelligence) What are your prices for quad, triple and double rooms?
- (Competitor & Market Intelligence) Is the VIP price for four sharing a room, or for a private room?
- (Competitor & Market Intelligence) Are meals included? The cost page says yes; the package pages say no.
- (Competitor & Market Intelligence) Are PKR 425,000 (Executive) and PKR 695,000 (VIP) current? VIP is the highest price in the survey.
- (Competitor & Market Intelligence) Is the Ramadan instalment offer live? Is it really PKR 550,000 for 3, 4 and 5-star alike? Must all instalments be paid before travel, and what happens after a missed payment?
- (Competitor & Market Intelligence) What do the Ramadan 2027 prices buy: how many days, which hotels, how many to a room?
- (Competitor & Market Intelligence) Are the UAE visa fees (PKR 27,000 and 40,000) current?
- (Competitor & Market Intelligence) Do you have real customer reviews - on Google, on Facebook, or in WhatsApp messages you have permission to quote?
- (Competitor & Market Intelligence) Can 'since 2014' and '10K+ travellers' be backed with records?
- (Competitor & Market Intelligence) Do monthly group departures really run? What are the next three dates, and who leads them?
- (Competitor & Market Intelligence) What are your office hours, and may customers walk in?
- (Competitor & Market Intelligence) Would you accept JazzCash, Easypaisa or Raast? Can all payment accounts shown be in the company's name?
- (Competitor & Market Intelligence) Which of the five positions do you want MavensFLY to hold?
- (Competitor & Market Intelligence) Do you want Urdu pages?
- (Chief Auditor QC: functional flow testing) Should tours be bookable online with a receipt, like Umrah packages? Today the booking form lets a visitor switch to any of 7 tours (AQC-04). If not yet, we remove them from that list.
- (Chief Auditor QC: functional flow testing) What is the largest group you would accept through the online form (for the travellers limit in AQC-05)?
- (Chief Auditor QC: functional flow testing) Do customers send you iPhone photos (HEIC) or only JPG and PDF? This decides whether the upload should convert them or refuse them with a clear message (AQC-01).
- (Chief Auditor QC: functional flow testing) Can you supply one real reference number from a recent website booking, so one Track lookup can confirm that new bookings appear there (A03-28, AQC-06)?
- (Chief Auditor QC: functional flow testing) Will a staging copy of the site and a test database be set up (A05-11)? Without it the real save can only be tested on the live site, which I recommend against.

## Findings that were thrown out

The Chief Auditor does not accept every recommendation. These were raised and rejected.

### Refuted by the skeptics (0)


### Set aside by the Chief Auditor (0)


## Search plan

Where you rank is not known. The site appeared in none of 24 test searches on 2 December, including its own name. That tool is US-based and is not Google, so it shows what kind of page wins, not your position in Pakistan.

No first-page position is promised, in seven days or after. What seven days can do: publish the repairs that are ready, resubmit the sitemap, have Google re-read about ten key pages, and correct the titles and facts those pages show.

Nothing here uses bought links, fake reviews, copied pages, hidden text or pages made only to catch a search. Two groups of existing pages come close to that line and are flagged for your decision: the 11 city agency pages (M-022) and the near-identical 5-day and 7-day Umrah pages (M-067).

### Your priority searches

The thirteen topics in your brief. Search volume and difficulty are not quoted because neither could be measured honestly: both need Search Console or a paid keyword tool.

| Topic | Intent | Page that should win it | Where you stand today | Who fills the results now | What to do | Why it is worth it | Findings |
|---|---|---|---|---|---|---|---|
| Umrah packages | Compare, buy | `/umrah-packages`, with `/umrah-packages/lahore` and the three package pages | Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console. | Price guides and city pages with a table of prices by days and hotel class: trips.pk, a Wego blog, ilmkidunya.com, news sites. | Rework the packages page so Umrah comes first and its questions are visible; 2027 in the titles; link the city pages from the menu; name hotels and room prices. | The widest Umrah search, on the page every other page links to. | M-019, M-015, M-017, M-036 |
| Umrah visa services | Know, buy | `/visas/saudi-arabia-umrah` | Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console. | Guides that state the fee, the requirements and the year. | Put the repaired form live (A1). Make one Umrah visa page out of five. Answer the mahram question once, with its source. | Sold on its own; the site quotes three prices for it. | M-001, M-066, M-159 |
| Hajj services | Know | `/hajj-packages` | Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console. | News sites and the Ministry of Religious Affairs. No travel agent. | Correct the passed deadline and retitle the page as what it is. Aim to be accurate, not to outrank the news. | Trust, and a list of interested people for the next season. | M-049 |
| Air ticketing | Compare, buy | `/flights` and `/group-tickets` | Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console. | Airlines and booking engines with live fares. | Do not chase fare searches. Aim these pages at Umrah tickets and Umrah group tickets, link them from the menu, and save the enquiry form. | Useful to customers already on the site; low for search. | M-017, M-003 |
| International flights | Compare, buy | `/flights` | Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console. | flydubai, Turkish Airlines, Expedia, Skyscanner, Booking.com, Trip.com. | The same page as air ticketing. An agent without live fares will not win this search; do not build pages for it. | Low. Effort is better spent on Umrah and visas. | M-017 |
| Hotel reservations | Buy | `/hotels` | Not measured and not among the 24 test searches. Needs Search Console. | Not examined. | Link the page from the menu, save its enquiry form, and name the hotels you really book with their distance from the Haram. | Sells with every Umrah package. | M-017, M-003, M-036 |
| Visit visas | Know, buy | `/visas` and its country pages | Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console. | Pages titled exactly “Dubai Visa Price in Pakistan” with fee tables; news sites that post each fee change. | Link the country pages from the visa cards (B5). Lead each title with the fee and 2027. Show one fee per visa with the date it was checked. | The pages already hold fee tables in rupees. They need to be found. | M-018, M-048, M-161 |
| Saudi Arabia travel services | Know, buy | No single page: Umrah packages, the Umrah visa page and the Saudi guides together | Not measured and not among the 24 test searches. Needs Search Console. | Not examined. | Link these pages to each other. Do not create a new page only to carry this phrase. | Carried by the Umrah and visa work. | M-017 |
| Makkah and Madinah hotels | Compare | `/hotels`, the hotel-distance guide and the Makkah and Madinah pages | Not measured and not among the 24 test searches. Needs Search Console. | Not examined. | Publish real hotel names, distances and room prices. Five of nine rival Umrah sellers compared already do. | The detail customers compare before they message an agent. | M-036 |
| International tours | Buy | `/tours` and the tour pages | Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console. | Tour pages by number of nights with a price per person. | A real picture of each place (the Baku page shows Istanbul), “from Pakistan” in the titles, and dates. | Seven tours with prices and no dates or booking route today. | M-087, M-151 |
| Northern Pakistan tours | Buy | No page exists | No page, so nothing to rank. | Not examined. | Create a page only if you sell these tours, with real routes, prices and dates from you. | Only if the service is real. | M-146 |
| B2B travel services | Buy | No page exists | No page, so nothing to rank. | Not examined. | Create a page only if you serve agents or companies, with your real terms. | Only if the service is real. | M-153 |
| Travel agency services | Local | The home page, `/travel-agency-in-lahore` and your Google Business Profile | Not measured. Not among the results of the test searches on 2 December (a US-based tool, not Google Pakistan). Needs Search Console. | A list article, Google Business Profiles, the Punjab tourism department’s licensed list, directories. | Say Lahore and travel agency in the home title. Make the Lahore page the real office page. Complete the Business Profile. Show the licence number and real reviews. | Walk-in and phone customers from your own city. | M-125, M-147, M-021, M-013, M-014 |

### What to do first for Google

- Put the invisible fixes live: 23 form pages go back out of Google, the sitemap is correct, lost addresses redirect again.
- Open Search Console, resubmit the sitemap and ask for about ten key pages to be re-read.
- Change 2026 to 2027 in titles and headings, and correct the Hajj page.
- Link the 88 unreachable pages (B2) and the visa country pages (B5).
- Confirm and complete the Google Business Profile.
- Put the repaired Umrah visa form live (A1).

Findings: M-059, M-060, M-020, M-015, M-017, M-018, M-021, M-001

### Direct answers (AEO)

The answers are mostly written already. They are in the wrong place: all 26 guides open with a slogan while the short answer sits in hidden data, the mahram question is asked and not answered, and no price or rule shows when it was last checked.

The specialist reports that Google no longer gives FAQ or how-to markup a special display, so the effort belongs in visible, dated answers under question headings, not in more markup.


Findings: M-163, M-159, M-161, M-124

### AI assistants (GEO and AIO)

An AI tool can open and read every page. It cannot learn who MavensFLY is with confidence: the company is described four different ways, no register backs “Government Registered”, the guides show no author, date or source, and outside the website a search found one job advert.

Access is not the problem: every AI crawler tested receives the full page. Trust in the facts is. An older copy of the site with a different Dubai visa fee is still served on the staff address, every page carries the same “last changed” date, and visa fees exist only in sentences that disagree with the page’s own table.

Two specialists looked at `llms.txt`, the fact sheet some sites publish for AI tools. The site’s old one was lost in the move. Neither found an AI provider that says it reads such a file. My ruling: last in the queue, and only with the approved company facts in it.


Findings: M-164, M-162, M-148, M-100, M-060, M-165

### Google Maps and local search

The Business Profile could not be found or checked from outside. On the site, 24 city pages tell Google there is a separate agency in each city, 11 pages present MavensFLY as a local agency where it has no office, and no page shows a map, directions or opening hours.


Findings: M-021, M-069, M-022, M-071, M-072

### Pages that compete with each other

Ten pages share three Umrah products, five share the Umrah visa, and each city has two pages. Merging them is right, but only after Search Console shows which address already gets clicks. Redirecting the wrong one would lose them.


Findings: M-067, M-066, M-022, M-065

## Accounts and access

For each account: what I found from outside, why it matters, what you gain and what I need. I change nothing in any account without your approval, I install no second copy of any tag, and I do not touch advertising campaigns or budgets.

| Account | Status | What I found | Why it matters | What you gain | Access I need | Your approval |
|---|---|---|---|---|---|---|
| Google Search Console | Blocked | A Google ownership record is in the domain’s DNS, so a property very probably exists. I have no access. Its last recorded reading was 16 November, before the new site. | It is the only place that shows which pages Google holds, which searches show the site and what Google could not read. | A true starting point, the sitemap resubmitted, and key pages re-read within days. | Add me as a user, connect it to this session, or send screenshots of Pages, Sitemaps and Performance. | Reading needs none. Submitting the sitemap and asking for re-reads: your go-ahead. |
| Google Tag Manager | Blocked | Container GTM-55QKTLFW loads on every page and is empty: no tags and no triggers. I read the published container file to confirm it (M-027). | It is the switchboard for all counting. Empty, it counts nothing. | Visits, WhatsApp taps, call taps and saved forms counted, with where each visitor came from. | Publish rights on the container, or you publish a container I prepare. | Yes, before anything is published. |
| Google Analytics | Blocked | No Analytics tag fires on the public site. An old Analytics stream still runs on the staff console and two old addresses (M-094). | Without it you cannot tell which page or channel brings enquiries. | Weekly numbers you can act on. | Editor access to the Analytics property. | Yes. One tag, installed once through Tag Manager. |
| Google Business Profile | Blocked | Could not be found or checked from outside (M-021). | For “travel agency in Lahore” the map listing matters more than the website. | Calls, directions and reviews from your own city. | Manager access, or screenshots of the profile. | Yes, for every edit to the profile. |
| Google Ads | Not started | No Ads tag or conversion on the site. No account access. No campaign was seen or touched. | If adverts run, they are running blind: no enquiry can be traced back to an advert. | Only after counting works: knowing which advert sells. | Read access, if you advertise. | No campaign or budget change is proposed. Conversion tracking only with your approval. |
| Bing Webmaster Tools | Not started | No ownership tag or file on the site. The fast-notify key is restored on the fix branch (M-120). | Bing also feeds several AI assistants. | A second search engine reading the correct sitemap. About ten minutes of work. | A Microsoft account; it can import from Search Console. | Yes. |
| Microsoft Clarity | Not started | Not installed. | Free recordings of where visitors tap and where they give up. | Shows why a form is abandoned, which numbers alone cannot. | A Microsoft account. | Yes: it adds a script to every page. Recommended only after Analytics is counting. |
| Social profiles | Not started | The site shows no social link although its contact description promises them, and three differently named profiles were found (M-116). | Customers and search engines use them to confirm the company is real. | One consistent identity. | Tell me which profiles are official. | Yes, before any link is added. |
| Conversion tracking | Not started | Two events already fire after a real save (a booking and a visa application), with nothing listening. WhatsApp and call taps are not counted (M-139). | These are your conversions. Today none is recorded. | A weekly count of real enquiries by source. | Comes with Tag Manager and Analytics. | Yes. |
| Cloudflare | Blocked | It sits in front of the site. Visitor and real-speed figures already exist there and have not been read (M-095). | It holds the only real-visitor speed data available today. | True speed for visitors in Pakistan, free. | Read access to the dashboard, or screenshots. | Reading needs none. Any setting change: your go-ahead. |
| Coolify (hosting) and Firebase (database) | Blocked | No access. No backup of the customer database was found (M-030). | This is where bookings, passports and receipts are kept. | A backup, and a safe place to test before release. | Read access first. | Yes, for any change. Nothing is ever deleted. |

## Decisions only the owner can make

Facts and choices nobody else can supply. Each one unlocks the findings beside it.

1. **Which register, and what number?** “Government Registered” is on every page. Tell me the register and the number, and whether “since 2014” and “10K+ travellers” are right. If a claim cannot be backed, it should come off. (Findings: M-013, M-164)
2. **The real policy wording** Refund, terms, privacy and payment pages each open with a notice that the wording is a placeholder, and the refund policy gives no amounts. I need your real terms. (Findings: M-012, M-052)
3. **2027, and the Hajj page** May I change 2026 to 2027 in titles and headings? And what should the Hajj page say now that the 30 November registration deadline has passed? (Findings: M-015, M-049)
4. **One fee for each visa** 11 visa pages give two different prices for the same visa, and the UK page quotes a government fee of GBP 115 where gov.uk says GBP 135. Confirm the fee for each country. (Findings: M-048, M-160)
5. **Should every enquiry form save to your staff console?** Today the hotel, flight, group-ticket, transport and contact forms and the Enquire panel keep nothing unless the visitor sends the WhatsApp message. Saving them adds records to the live database, so it is your call. (Findings: M-003, M-004)
6. **Should “Book” ask for a bank receipt first?** Book, Enquire and Request a quote all open a form that will not submit without a bank receipt, before any price is confirmed. And should the seven tours be bookable online at all? Today they are offered in the booking form with no booking page. (Findings: M-005, M-041)
7. **The words the booking form shows while it sends** Live since 3 December as you approved in A6; tell me if you want any word changed. While sending: “Sending your booking… Please keep this page open until you see your booking reference.” After 20 seconds with no save: “This is taking longer than usual. Your booking is not confirmed yet. Keep this page open, or send your details to us on WhatsApp now.” If the save is refused: “We could not send your booking. Your details are still on this page. Please try again, or send them to us on WhatsApp.” The remaining wording is quoted in the approval pack under A6. (Findings: M-002)
8. **The mahram rule, and the other rules stated as current** The visa page asks whether women under 45 need a mahram and does not answer; two guides say the opposite of each other. Tell me the rule you want stated and its official source. (Findings: M-159)
9. **City agency pages** 11 pages present MavensFLY as a travel agency in cities where it has no office. Redirect them into the Umrah city pages, or reword them as “serving the city from Lahore”? Decide after Search Console shows whether they get clicks. (Findings: M-022, M-056)
10. **Personal accounts on the payment step** Customers are told to pay into two personal “Owner’s accounts” while the page says “official company account”. Keep, relabel or remove? (Findings: M-051)
11. **The sign-in page** Sign In and Create account are live and answer “sign-in is not connected in this preview”. Remove the page until it works, or connect it? (Findings: M-053)
12. **One spelling of the name, one set of contact details** The name is written at least seven ways, and customer quotations carry two phone numbers and a Gmail address that appear nowhere on the website. Tell me the one name, number and email to use everywhere. (Findings: M-054, M-016)
13. **The Ramadan instalment offer** Instalments run past the trip, three hotel classes share one price and the enrolment form does not exist. Confirm the real terms or pause the offer. (Findings: M-035)
14. **Database rules and backups** The rules let a stranger set fields only staff should set on a new record, and no backup was found. You asked that rules are not changed without approval. Do I have your go-ahead to prepare and test a correction, and to set up a backup? Checked on 3 December: the staff console’s deploy pipeline has not finished since 2 October, so neither the console’s Firebase copy nor the database rules have been published since then. A one-line repair of the check that stops it is ready on a branch. Once it passes, the pipeline publishes the rules in the code to the live database in the same run: they differ from the rules published on 2 October by one 18-line addition for the quotation wizard (24 November), and nobody can say whether the live rules still match 2 October without reading them. So the repair waits for this answer, and for a comparison with the live rules and a test away from the live database first. For the staff console you chose that order on 3 December (compare, test away from the live database, then release batch by batch with your approval); the comparison needs your Firebase access, or the live rules as text. (Findings: M-029, M-030, M-031)
15. **Campaign pages made in the staff console** The console’s Marketing Pages gives each campaign an address on the public site (`/promo/…`), and the public site answers “Page not found” for it. The pages work only on the staff address. If any advert or message points at one, it is losing visitors today. Should the public site serve them, or should the console stop offering those links? (Findings: M-158)
16. **The old copies of the site** Three older copies still answer on other addresses, and an old staff console still works on two of them. May they be taken down? Decide this together with the console question BF-123: the console’s catalogue screens (packages, group fares, rates, visas, website words) show their changes only on these old copies, so taking them down leaves those edits showing nowhere. (Findings: M-100)
17. **Three old addresses** `/mavensfly-umrah-packages`, `/28-days-umrah-packages` and `/donate-and-apply-umrah-for-free` used to exist. On the fix branches they forward to `/umrah-packages`. Is that the right destination, and does the free-Umrah programme still run? (Findings: M-061, M-062)
18. **How you want to collect reviews** Real reviews from real customers, on Google first. I will not write, buy or adapt any. Tell me who asks customers and when. (Findings: M-014)

## Waiting for approval

You answered every item of the first [approval pack](https://claude.ai/artifact/P3Wg7BS51LYBVf4t9tD3um), and you approved all eight proposals of the [round 2 pack](https://claude.ai/artifact/1Y4wdpsywc8uATzXGkWbUj) as built; all of it is live. You approved the staff console [approval page](https://claude.ai/artifact/AvXvaLayDQX7zn1w4ZEbjv) on 3 December. What is still open is below.

- **One real test booking**, please: Umrah Economy, your own WhatsApp number, “Send documents on WhatsApp instead”, “Cash at our Lahore office”. You should see “Sending your booking…” and then “Booking received!” with a reference, and find it in your staff console.
- **The package facts** asked in the [round 2 pack](https://claude.ai/artifact/1Y4wdpsywc8uATzXGkWbUj) (optional): hotels, nights, meals, room prices, dates and the VIP wording for the package pages. Nothing on those pages was invented while they are missing.
- **Seven small questions left from round 2** (optional, listed at the end of the [round 2 pack](https://claude.ai/artifact/1Y4wdpsywc8uATzXGkWbUj)): 11 or 12 departure cities, one hotel fact per package, the home banner’s photo credit on phones, the phone menu’s WhatsApp and Call buttons, ‘Track’ instead of ‘Enquire’ in the bar, the PDF brochure label, and the bar’s Call button on tablets. Nothing changes for them until you answer.
- **The staff console [approval page](https://claude.ai/artifact/AvXvaLayDQX7zn1w4ZEbjv)**: 21 questions had no recommended answer and stay open; each holds only the items the page names, and the screens keep today’s behaviour, described honestly, until you answer. Your Firebase access is also needed before any console batch can go live (see Database rules and backups).
- Decided on 3 December and live since 3 December: the invisible fixes; **A1** to **A6**; **B1** (Option A) to **B5**; the two button repairs; the three small repairs; the email repair; the Hajj page note.
- Decided on 3 December and live since 4 December: **C1** to **C7** and **S1**; the four small repairs; the phone hint on the four quick enquiry forms.

