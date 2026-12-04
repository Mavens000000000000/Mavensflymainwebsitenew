## Read this first

The website is well built and honestly written. It is not yet doing its job, which is to bring you enquiries you can see and follow up.

Three things stand in the way. **Most enquiries leave no trace:** several forms save nothing, WhatsApp and call taps are counted nowhere, and the tracking container on every page is empty ({{A15-03, A15-05, A18-01}}). **Customers cannot find what is already written:** the menus reach 7 of the 168 pages ({{A07-01}}). **Google has not been read:** the site appeared in none of 24 test searches, and the last recorded look at Search Console was on 16 November, before the new site replaced the old one ({{A08-16, A12-01}}).

One finding is critical. The Umrah visa card on `/visas/saudi-arabia-umrah` takes a passport copy and a bank receipt, shows a reference number and saves nothing ({{A01-01}}). You approved the repair as item A1 and it has been live since 3 December.

None of this needs a rebuild. Pages are complete before any script runs, nothing shifts on a phone, there is no broken link on 168 pages and the three core Umrah prices agree everywhere. The work is to connect the forms and the counting, correct what customers can see is unfinished, and put proof beside the claims the site makes.

## What matters most

1. **A visa form that saves nothing.** Critical. A customer can pay, upload a passport and believe they have applied while your team receives nothing. Repaired and tested; approved by you as A1 and live since 3 December. (Findings: {{A01-01}})
2. **Booking and visa forms say “received” too early.** “Booking received!” and a reference appear before anything is saved. If the save fails or the connection stalls, nobody is told. That part is repaired, approved by you as A6 and live since 3 December. Still open: the same forms refuse photos over 600 KB, tick files of the wrong kind, and accept PDF receipts the staff console cannot open. (Findings: {{A05-02, A15-08, AQC-01, A17-05}})
3. **Enquiries that are never saved or counted.** The hotel, flight, group-ticket, transport and contact forms, and the Enquire panel on every page, keep nothing unless the visitor presses Send in WhatsApp. No visit, WhatsApp tap or call tap is counted, so you cannot see where customers come from. (Findings: {{A15-03, A15-05, A18-01}})
4. **Customers cannot find most of the site.** Before 3 December the menus and footer reached 7 pages, and 88 pages, including Hajj, flights, hotels and all four policies, could not be reached from the home page. On the visa page, 19 of 20 country cards opened WhatsApp instead of the country page that shows the fee. B2 and B5, live since 3 December, link every section and each visa card to its country page, so 111 of the 168 pages could be reached from the home page; since 4 December, when the new Umrah packages page (C2) links the 12 city pages, 135 can. (Findings: {{A07-01, A03-05, A03-15}})
5. **Customers can see that the site is unfinished or out of date.** Builder’s notes on 166 pages (repaired: A3 and A4, live since 3 December). All four policy pages open with a notice that their wording is a placeholder. 37 titles still say 2026. The Hajj page urges registration before a deadline that passed on 30 November. 11 visa pages give two prices for one visa, the UK page quotes a government fee that is out of date, and the Umrah visa pages answer the mahram question both ways. (Findings: {{A15-09, A01-08, A08-03, A08-04, A19-07, A14-01, A09-02}})
6. **Claims with no proof beside them.** “Government Registered” is on every page with no register or number named. “Since 2014” and “10K+ travellers” stand unproven. The reviews page is empty while all ten rival sites compared show reviews or a rating. Only you can supply the proof; nothing may be invented. (Findings: {{A02-02, A13-09}})
7. **Google and Google Maps have not been read.** Nobody knows which pages Google holds today or where the site ranks, and the Business Profile could not be checked from outside. Both need your Google account. Until then every ranking statement would be a guess, so this report makes none. (Findings: {{A12-01, A08-16, A13-10}})
8. **Risks behind the scenes.** The database rules let a stranger set fields only staff should set. No backup of the customer database was found. The staff console’s automatic checks have failed on every change since 2 October. Prices are typed by hand into up to 45 files, the console’s price editor no longer changes the website, and campaign pages made in the console show “Page not found” on the public site. (Findings: {{A17-03, A05-18, A05-10, A05-03, A05-04, A05-91}})
9. **Phones on slow data wait for the main picture.** Before the releases the main picture arrived in 3.9 to 7.0 seconds on a simulated slow phone, against a target of 2.5. Measured again on the live site after the releases of 3 December, it arrived in 2.2 to 3.7 seconds, and 9 of the 16 pages tested met the target. The 7 that did not opened with the heaviest photographs (the home photograph alone was 323 KB). Lighter versions of the same photographs went live on 4 December (S1 in design round 2). Measured again on the live site that afternoon, the main picture arrives in 1.8 to 2.6 seconds and 12 of the 16 pages meet the target (on the Hajj page the largest thing on the first screen is now its introduction text); the 4 that do not (the home page, the Umrah packages page, the booking form and the Ihram guide) miss it by 0.01 to 0.12 seconds. (Findings: {{A06-03, A06-01}})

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

A second, independent reviewer then tried to disprove each specialist’s findings. {{count:rechecked}} of the {{count:agents}} reports have been through that re-check. Each finding says whether it has been.

As Chief Auditor I merged the {{count:issues}} issues that survived into {{count:masters}} findings, one per cause, set each priority and rejected or downgraded recommendations that were fashionable, unproven or outside the rules you set.

Nothing was clicked or submitted on the live site, no test touched the database, and no file of the live site was changed.
