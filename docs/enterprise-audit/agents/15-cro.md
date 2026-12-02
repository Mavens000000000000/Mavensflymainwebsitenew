# Agent 15 — Turning more visitors into enquiries

Audit date: 2 December 2026. I changed nothing. I never tapped or submitted anything on the live site. Every form test was run on the private local copy, which the evidence pack shows is the same files as the live site.

No conversion rate appears in this report. There is no analytics access, and the site is not collecting any numbers today (see point 4 below).

## The five things that matter most

1. **The Umrah visa form tells customers "your application is with our team" and saves nothing.** The form on the Umrah visa page (linked from the home page and the footer of every page) takes a WhatsApp number, a passport copy and a bank receipt, shows the bank accounts, then gives a reference number. Nothing is sent to staff. No record, no files, no WhatsApp message. A customer can pay and wait for a visa nobody knows about. *(A15-01, Critical)*
2. **Most of what visitors do is never kept.** Only three things save a record for your staff: the package booking form, the trip planner and the visa application forms. The planner is linked from one page. The visa application forms are linked from none. Everything else (every WhatsApp button, the Enquire button, the contact form, the hotel, flight, group and transport forms) only prepares a WhatsApp message. If the visitor does not press Send, they are gone. For the four service forms the saving code exists but was never switched on. *(A15-03, A15-05, A15-10, A15-16)*
3. **On a phone, most pages do not ask for the enquiry.** 152 of 167 pages show no enquiry button of their own on the first screen. On the twelve "Umrah packages from Lahore / Karachi / …" pages the only quote button is eight screens down. *(A15-06)*
4. **Nothing is being counted.** The Google Tag Manager box that every page loads is empty: no tags inside. WhatsApp taps and phone taps are not recorded anywhere. You cannot see how many people enquire, from which page or which advert. *(A15-04)*
5. **The booking form asks for payment proof before a price is confirmed, and its confirmation cannot be trusted.** "Request a quote — free, no obligation" leads to a form that will not submit without a bank receipt or a cash-at-Lahore choice. It says "Booking received!" before anything is saved, the reference number then changes, and the PDF it offers says "Preview copy - not a live booking." *(A15-07, A15-02, A15-09)*

## What I looked at

- The first screen of every page on a phone, using the evidence pack (SWEEP "First screen" list and the screenshots) and my own measurement of every enquiry button on all 167 real pages.
- Every way to enquire or book, on the local copy, with an automated phone-sized browser: home enquiry form, the Enquire sheet, package → booking (all three steps), visa application, the Umrah visa page form, the trip planner, the hotel / flight / group / transport forms, the contact form, the track page, WhatsApp buttons and phone links.
- For each: how many boxes, how many steps, which are required, every error message, and what the visitor sees when it works and when it fails.
- The site's code, to learn what the live site keeps for staff and what it only sends to WhatsApp.
- Trust at the point of decision: prices, what is included, policies, bank details, proof.
- Friction: page length, where forms sit, dead ends, speed (from the evidence pack).
- Measurement: every tracking call in the code, and the public Tag Manager file.

My test scripts, screenshots and results are in
`/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/15`.

## What is working — keep it

- **WhatsApp buttons inside pages come with a written message.** 223 of the 258 WhatsApp links inside page content already carry the package, tour or visa name, for example "I am interested in the Economy Umrah package (15 days, from PKR 285,000)". Staff know at once what the person wants.
- **The price bar on package and tour pages.** On the 10 package and tour pages the price and one button stay fixed at the bottom of the phone screen. One clear next step.
- **Honest prices.** "From · per person", quad-sharing explained, and an "included / not included" list on every package page.
- **Payment safety wording.** "No online card payment", "we never change bank details over a call or message", and Copy buttons beside each account detail.
- **Short forms.** Booking needs no account and no name: two required boxes to start. Dates are optional on the service forms.
- **The visa application lets people submit without paying first** ("Decide with our team (recommended)") and send documents on WhatsApp.
- **The trip planner.** Tap-only choices, then name and number, saved with every answer. It is the best lead form on the site.
- **Lead source is already captured.** Advert click codes and referrers are stored and attached to saved enquiries.
- **The booking form's own error messages are clear** ("Please upload all required documents (2 remaining).").
- **No links take visitors to other websites.** Only WhatsApp and phone.
- **Nothing breaks on phones.** No page fails to load, none scrolls sideways.
- **No fake proof.** The reviews page honestly says none are published, and stock photos are labelled. Keep that honesty; add real proof, never invented proof.

## How a visitor becomes an enquiry today

### The first screen on a phone, by page type

- **Home page:** 10 things to tap. Two belong to the page: "WhatsApp Enquiry" (the clear main button) and "View Umrah packages". One obvious next step. Good.
- **Package and tour pages (10 pages):** a price bar with one button, "Enquire". One obvious next step. Good. (On these pages the price bar sits on top of the usual bottom menu, so Home, Packages, Track and Contact are only in the top menu.)
- **Umrah listing:** a search box, a sort list and filter chips. Nothing to enquire with.
- **146 of the 168 pages:** exactly 8 things to tap: the phone number, the logo, the menu and the five bottom-bar items. None belongs to the page (evidence pack, sweep.json). The only next step on offer is the round Enquire button. Counting real enquiry buttons only, 152 of 167 pages have none on the first screen.
- The fixed header and bottom bar cover 17% of the phone screen; 26 to 29% on package pages (evidence pack, SWEEP).

### What reaches your staff, and what does not

From the code, and from local tests with a stand-in database (the site's own built-in test switch):

| What the visitor does | Kept for staff? |
|---|---|
| Package booking form (3 Umrah packages) | Yes: booking, documents, receipt |
| Visa application forms, 19 countries (`/apply-visa/…`) | Yes, but no page links to them |
| Trip planner (`/plan`) | Yes, with name and number, but only About links to it |
| Hotel, flight, group ticket, transport forms | **No.** Code written, not switched on for these pages |
| Enquire button and home enquiry form | **No.** Switched off; the form asks for no number |
| Contact form | **No.** Opens WhatsApp only |
| Any WhatsApp button, any phone link | **No.** Not kept, not counted |
| Umrah visa form on the visa page | **No, and it says yes** |

### Journey 1 — Lands on the home page

1. First screen: headline, a long paragraph, one button "WhatsApp Enquiry". Clear enough.
2. That button opens an **empty** WhatsApp chat. The visitor must think of what to write. *(A15-22)*
3. The "Start your enquiry" form is 1.2 screens down. Three dropdowns, then "Check options". No options appear; a second button "Continue on WhatsApp" appears. Then Send in WhatsApp. Nothing is kept if they stop. Choosing "Air ticket" still sends "Duration: 15 days". *(A15-05)*
4. Speed: in the lab test the home page's main picture took 7.0 seconds to show on a simulated slow phone (evidence pack, LIGHTHOUSE). Agent 06 covers this.

### Journey 2 — Lands from Google on an inner page (most pages)

1. First screen: photo, headline, price chips. **No enquiry button in the page.** The only choices are the small phone number at the top and the bottom bar.
2. The round **Enquire** button opens a sheet set to "Umrah package · 15 days · Lahore", whatever page the visitor is on (I tested it on the UAE visa page and the hotels page). Four actions before staff hear anything: Enquire → Check options → Continue on WhatsApp → Send. On a small phone (360×640) the "Continue on WhatsApp" button is below the visible part of the sheet. *(A15-05)*
3. The page's own button comes late: typically 2.75 screens down; 7.7 to 8.2 screens on the city Umrah pages; 8.4 on Tours; 5.5 on Hotels. `/umrah-packages` and `/faqs` have none. The FAQ page is 13.9 screens long, about 8 of them a list of guide links shown twice. *(A15-06, A15-25)*
4. Once the visitor scrolls, the phone number (12 px text) leaves the screen. The bar keeps Home, Packages, Enquire, **Track** and Contact. No WhatsApp, no Call. *(A15-21)*

### Journey 3 — Umrah package → booking

1. Package page: the price bar says "Enquire". The page also says "Request a quote — free, no obligation". Both go to the booking form. *(A15-07)*
2. Booking page: the first box is 1.9 screens down, below the banner and a package card. In that card a button says "Download PDF brochure"; it opens WhatsApp, there is no PDF. *(A15-18)*
3. Step 1: package, travellers (set to 2), email (optional), WhatsApp number. Easy.
4. Step 2: upload photo, passport and CNIC, each under 600 KB. A normal camera photo is refused with "A phone photo or screenshot works best." The way out, "Send documents on WhatsApp instead", opens WhatsApp immediately, mid-form. *(A15-08, A15-17)*
5. Step 3: 3.2 screens long. Four bank accounts (two company, two in a personal name), then a note to send the receipt on WhatsApp, then a required receipt upload. No "confirm the price first" choice, although the page says prices are confirmed "before you pay anything". *(A15-07, A15-17)*
6. No link to the refund policy or terms anywhere in the form or the footer. *(A15-15)*
7. Submit: "Booking received!" appears at once with a temporary reference. The real save runs afterwards. When it finishes, the reference on screen changes. If it fails, the visitor is thrown to the top of the page and the error is more than three screens below. *(A15-02)*
8. "Download Booking PDF" gives a PDF ending "Preview copy - not a live booking." *(A15-09)*
9. If the phone's Back button is pressed on step 2, the visitor leaves the form. A page reload wipes everything, and paying by bank transfer means leaving for the banking app. *(A15-18)*

### Journey 4 — Tours

1. Tour page: price bar "Enquire" opens WhatsApp with the tour name. Good.
2. Nothing is kept or counted. Tours cannot be booked online (the booking form lists tours, but no tour page links to it).

### Journey 5 — Visit visas

1. Visa hub: every country is listed **twice** (40 cards for 20 entries; the page is 11.8 screens long). Each card says "Enquire on WhatsApp". **No fee shown**, and no link to the country page that has the fee table. *(A15-25, A15-10)*
2. Country pages (13 of them reachable only from Google): the fee table is there, sometimes next to a second, different fee ("PKR 27,000" then "approx PKR 20,000–32,000") and the words "(live SEO copy)". The headline "From PKR 10,000" for UAE is the child rate. The first button, "Apply on WhatsApp", is 4.9 screens down. *(A15-19, A15-09, A15-06)*
3. The page describes "Apply — 3 steps". The real 3-step application form exists at `/apply-visa/<country>` and saves to staff, but nothing links to it. *(A15-10)*
4. If someone does reach the application form: it starts 1.8 screens down; every upload box shows "This file is larger than 600 KB" before a file is chosen; after each step the page jumps back to the top; after Submit the confirmation is two screens below, so the visitor sees only the banner. If the save fails it still says "Application received!". *(A15-11, A15-12, A15-02)*

### Journey 6 — Umrah visa

1. Home page and every footer link to `/visas/saudi-arabia-umrah`.
2. The form there looks like the real one: number, visa type, passport upload, bank accounts, receipt upload, Submit.
3. It gives a reference and "Your application is with our team." **Nothing is sent or saved.** With an empty number, "Continue" does nothing and shows no message. *(A15-01, A15-11)*

### Journey 7 — Trip planner

1. Found only through one link on the About page. *(A15-16)*
2. Five steps, about ten taps, then name and number. "Continue" looks active before a choice is made but does nothing. *(A15-11)*
3. Result: "Plan received — our specialist is reading your brief now", plus a WhatsApp button and a note "Preview: … nothing is saved in this preview." On the live site the plan is saved, so the note is wrong; and if the save fails the screen says "received" anyway. *(A15-09, A15-16)*

### Journey 8 — Hotels, flights, group tickets, transport

1. These pages are not in the menu. Visitors arrive from Google.
2. The form is 3.2 to 5 screens down the page. Four or five boxes with sensible defaults, plus the WhatsApp number.
3. A number typed as "+92 300 …" or any overseas number is refused. *(A15-13)*
4. "Your enquiry is ready" → "Continue on WhatsApp" → Send. The number the visitor typed is not kept. *(A15-03)*

### Journey 9 — Contact page

1. First screen: "Talk to a person, not a form." The phone number chip under it is not tappable.
2. The page promises "every enquiry gets a reference". The form sends no reference and saves nothing. With one box left empty the button does nothing and shows no error. After sending, the page looks unchanged. *(A15-14, A15-11)*
3. No opening hours, no map link.

## What is wrong (verified)

Each item has its evidence and exact quotations in `15-cro.json`.

**Critical**

- **A15-01 — The Umrah visa page form confirms an application and saves nothing.** Tested: all three steps completed, reference shown, zero requests, zero saves, WhatsApp not opened.

**High**

- **A15-02 — "Received" is shown before the save; the reference then changes; a failed save is hidden.** Tested with a slowed and a failing stand-in database: two different references on one booking; on failure the visa page still said "Application received!".
- **A15-03 — Hotel, flight, group and transport forms take the number and keep nothing.** The saving script is loaded on 26 pages, none of these four.
- **A15-04 — Nothing is counted.** The public Tag Manager file for this site contains 0 tags. The code fires only two events (saved booking, saved enquiry) and nothing listens.
- **A15-05 — The Enquire button: generic Umrah message, no contact detail, nothing kept, mislabelled "Check options".**
- **A15-06 — No enquiry button on the first phone screen of 152 of 167 pages.**
- **A15-07 — Booking will not submit without a receipt or a cash-at-Lahore choice,** against "Prices are confirmed in writing before you pay anything."
- **A15-08 — Files over 600 KB are refused.** A 2.5 MB test photo was rejected in both the passport and the receipt box. The receipt has no WhatsApp alternative.
- **A15-09 — Build notes on live pages.** "Live URL: /…" in the breadcrumb of 166 pages; "nothing is saved in this preview"; booking PDF "not a live booking"; policy pages saying their wording is a "placeholder"; "(live SEO copy)" on 14 visa pages.
- **A15-10 — The visa hub shows no fees, and 19 visa application forms and 13 visa fee pages have no link pointing to them.**

**Medium**

- **A15-11 — Dead-looking buttons.** Error messages never appear on the contact form and the Umrah visa form, always appear on visa uploads, and the planner's Continue is silently disabled.
- **A15-12 — Visa application jumps to the top after every step; the confirmation is out of sight.**
- **A15-13 — Service forms accept only "03xx xxxxxxx".**
- **A15-14 — Contact page promises a reference that does not exist.**
- **A15-15 — Refund, terms, privacy and payment pages are linked only from each other.**
- **A15-16 — The trip planner is nearly hidden and says "Plan received" even when the save failed.**
- **A15-18 — Booking form: late start, a "download" button that opens WhatsApp, progress lost on Back or reload,** and choosing a tour creates an address that gives "Page not found" on reload.
- **A15-19 — Prices that disagree with each other** on visa pages; three Ramadan hotel classes at the same PKR 550,000; an "enrolment form" that does not exist.
- **A15-23 — Hajj page asks people to register before 30 November 2026.** That date has passed.
- **A15-25 — Two main-menu pages show their lists twice.** The visa hub has 40 cards for 20 countries. The FAQ page has 52 guide links for 26, about 8 of its 13.9 screens, and prints each guide's web address as text.

**Low**

- **A15-22 — Menu, header, footer and home banner WhatsApp links open an empty chat** (four such links on every page).

### Works today, but could be better (my recommendation, not a fault)

- **A15-17 — The payment step is 3.2 phone screens long.** Four bank accounts, two of them in a personal name, then a "send the receipt on WhatsApp" note above the box that demands an upload. Shorter, with company accounts first and one instruction, would lose fewer people.
- **A15-21 — The phone's bottom bar has a place for Track but none for WhatsApp or Call.** The phone number at the top is 12 px and scrolls away.

### Missing, and only you can supply it

- **A15-20 — Proof at the moment of paying.** I searched the visible text of every page: no registration or licence number, no customer review, no opening hours. The reviews page says "No reviews published yet." The site does say "Government Registered", "24/7 human support", "Secure checkout" and, on About, "10K+ Happy Travelers". I could not verify any of these. Show what you can prove; remove what you cannot.

## What I recommend

### A. Quick wins that need no visual redesign

These are repairs. Nothing is redesigned. Where a visitor would notice anything at all, I say so.

1. **Make the Umrah visa form really save** (connect it to the code the application pages use), or see B1 for the faster visible route. *(A15-01)*
2. **Show "received" only after the save has finished,** with the final reference; show failures where the visitor is looking. *(A15-02)*
3. **Switch on saving for the hotel, flight, group and transport forms:** add the seven script lines the home page already has. I tried this in a test browser and it works: the enquiry and number were saved. One guard is needed first, so a wrongly typed second attempt is not saved too. Tell staff; new enquiries will appear in the console. *(A15-03)*
4. **Shrink photos in the browser before upload** so any camera photo fits. *(A15-08)*
5. **Fix the error messages** so every form says what is missing, and stop the upload warnings showing before a file is chosen. The wording is already on the pages; visitors will simply see it when they make a mistake, and not before. *(A15-11)*
6. **After each visa step, scroll to the form, not the top of the page.** *(A15-12)*
7. **Accept +92 and overseas numbers on the service forms.** *(A15-13)*
8. **Give the empty WhatsApp links a starting message with the page name.** *(A15-22)*
9. **Remove the repeated second copy of the lists** on the visa hub and the FAQ page. The only thing a visitor notices is that the repeat is gone. *(A15-25)*
10. **Add tracking events in the code** for WhatsApp taps, phone taps and form steps. They start counting once item C1 is done. *(A15-04)*

### B. Changes a visitor will see — these need your approval of screenshots or wording

1. **Umrah visa page, fast route:** replace the dead form with one button to the working application page. *(A15-01)*
2. **One clear WhatsApp button under the headline of every landing page,** with a message naming that page. Start with the twelve city Umrah pages. *(A15-06)*
3. **Remove the build notes:** "Live URL", "Preview", the PDF line, "(live SEO copy)", and the "placeholder wording" note once you have confirmed the policy text. *(A15-09)*
4. **Visa hub:** show the fee on each card, link to the country page, and add "Apply online". *(A15-10)*
5. **Enquire sheet:** start on the service that matches the page, rename the button, open WhatsApp in one tap. *(A15-05)*
6. **Policy links** in the footer and beside the Submit button on payment steps. *(A15-15)*
7. **Trip planner:** link it from the home page, menu, tours and contact pages; make the result screen truthful. *(A15-16)*
8. **Contact page:** real reference, a "Sent" message, tappable phone number, opening hours, map link. *(A15-14)*
9. **Booking form:** start the boxes higher, relabel the brochure button, keep progress on Back and reload. *(A15-18)*
10. **Prices:** one fee statement per visa; adult fee as the "from" price; correct the Ramadan offer text. *(A15-19)*
11. **Hajj page:** replace the passed deadline with what is true today. *(A15-23)*
12. **Bottom bar:** try WhatsApp in place of Track; make the phone number easier to tap. *(A15-21)*

### C. Decisions only you can make

1. **Google account:** add a Google Analytics tag in Tag Manager and publish it. Without this, nothing can be measured. *(A15-04)*
2. **May the Enquire form ask for the WhatsApp number,** so enquiries are kept even without Send? *(A15-05)*
3. **"Confirm the price first, pay after" on package booking,** as the visa form already has. *(A15-07)*
4. **Which bank accounts customers see first.** Company accounts in front, the personal ones behind "More accounts"? *(A15-17)*
5. **Proof you can show:** registration and licence numbers, real reviews, opening hours. *(A15-20)*

## Test backlog, in order

First, two things that make testing possible:

- **Step 0a.** Switch on measurement (A15-04).
- **Step 0b.** Put a short tag in each ready-made WhatsApp message (for example "ref: lahore-top"), so staff can count where chats start even without Google tools (A15-22).

Traffic is not known. If it is low, a split test takes too long. Use before-and-after comparisons over equal weeks, change one thing per page type at a time, and do not compare a Ramadan or Hajj peak with a quiet week. I give the expected direction only; any percentage would be invented.

1. **WhatsApp button under the headline on landing pages** (start: 12 city Umrah pages).
   - Why: today the first button is 8 screens down.
   - Expect: more WhatsApp taps and chats from these pages.
   - Effort: M. Needs screenshot approval.
   - Measure: WhatsApp taps per 100 visits to those pages; chats that begin with that page's message.
2. **"Confirm the price first" as the default on package booking.**
   - Why: paying before a quote is the biggest ask on the site.
   - Expect: more bookings submitted; fewer with a receipt attached at once.
   - Effort: M. Owner decision.
   - Measure: bookings submitted per 100 visitors who open the booking page; how many become paid (staff count).
3. **Enquire sheet with a number box, one tap to WhatsApp, matched to the page.**
   - Why: it is the only button always on screen.
   - Expect: more saved enquiries; more chats; fewer "what do you need?" replies.
   - Effort: M. Owner decision.
   - Measure: saved enquiries per day from the sheet; share of sheet opens that reach WhatsApp.
4. **WhatsApp in the bottom bar instead of Track.**
   - Why: one tap instead of three.
   - Expect: more WhatsApp taps from the bar. Watch Track visits to see nobody is lost.
   - Effort: S. Needs screenshot approval.
   - Measure: WhatsApp taps from the bar per 100 visits.
5. **Visa hub with fees, country links and "Apply online".**
   - Why: fee shoppers cannot see fees; the application form gets no visitors.
   - Expect: more visa applications saved; visa chats that start with a fee already known.
   - Effort: M. Needs screenshot approval.
   - Measure: visa applications saved per week; visa WhatsApp taps.
6. **Automatic photo shrinking.**
   - Why: camera photos are refused today.
   - Expect: "file too large" messages near zero; more people passing the documents step.
   - Effort: M. No approval needed.
   - Measure: count of "file too large" messages (new event); step 2 → step 3 rate.
7. **Shorter payment step:** company accounts first, upload box and Submit straight after.
   - Expect: more people who reach payment go on to submit.
   - Effort: M. Owner decision.
   - Measure: reached step 3 → submitted.
8. **Real proof beside the buttons:** registration line and two or three genuine reviews.
   - Expect: more taps on Book and WhatsApp on package pages.
   - Effort: M, after you supply the proof.
   - Measure: button taps per 100 package-page visits.
9. **Trip planner linked from home, menu, tours and contact.**
   - Expect: more complete saved leads.
   - Effort: S. Needs screenshot approval.
   - Measure: planner leads per week in the console.
10. **"Book" or WhatsApp button on each package card of the listing.**
    - Expect: more people going from the listing to an enquiry.
    - Effort: S. Needs screenshot approval.
    - Measure: taps from the listing page.
11. **Booking form that starts under the heading.**
    - Expect: more people completing step 1.
    - Effort: M. Needs screenshot approval.
    - Measure: opened booking page → step 1 done.
12. **Refund and terms links beside Submit.**
    - Expect: steadier submit rate; fewer "what if I cancel" chats.
    - Effort: S. Needs approval.
    - Measure: submit rate; taps on the policy links.

## Opportunities

- **Keep the number from step 1** of booking, visa and planner, so staff can message people who started and stopped. Add a one-box "WhatsApp me the price" form to landing pages. *(A15-24)* This needs your decision, and the form should say staff will message the number.
- **Follow-up on unfinished forms** becomes a simple daily task once numbers are kept.
- **A language test** for the ready-made WhatsApp messages (English, Urdu, Roman Urdu), if your customers mostly write in Urdu. I have no evidence either way; you know your customers.

## What I could not check, and what I would need

- **Any conversion rate, visitor count or drop-off figure.** Needs Google Analytics set up (it is not) or Cloudflare visitor numbers.
- **What the live site does after a real submit.** I must not submit there. I read the code and tested the same files locally with a stand-in database. A supervised test on a staging address would confirm it end to end.
- **Whether staff are alerted to new web bookings and enquiries, and how fast they reply.** Needs a word from your team, or reply-time figures from WhatsApp Business.
- **Whether a booking reference can be found on the live Track page.** The repair is in the server code in this repository; I could not confirm it is deployed.
- **Real phones.** I used a phone-sized Chromium browser only. iPhone Safari, in-app browsers and the jump into the WhatsApp app need a hands-on test on two or three real handsets.
- **Customers' real photo sizes and connection speeds.**
- **Registration, licences, years in business, customer numbers, reviews.** These are statements on the website. I did not verify any of them.

## Questions for the owner

1. Has any customer quoted an "MF-REQ" reference for an Umrah visa that staff could not find?
2. May the Enquire form ask for the visitor's WhatsApp number, so the enquiry is kept even if they never press Send?
3. Should package booking allow "confirm the price first, pay after", as the visa form does?
4. Are the `/apply-visa` application pages meant for the public, or only for links your staff send?
5. Should customers see all four bank accounts, or the company accounts first?
6. Which registration or licence numbers can be shown, and who issued them?
7. What are the office and phone hours, and who answers WhatsApp at night? The site says "24/7".
8. Do you have real customer reviews that customers allow you to publish?
9. Is the Ramadan instalment offer really PKR 550,000 for 3-star, 4-star and 5-star alike?
10. Hajj: has the 30 November 2026 deadline moved, and do you sell Hajj packages? The page says "no Hajj packages sold here".
11. How are staff told when a web booking or enquiry arrives, and how quickly should they reply?
12. Who has the login for Google Tag Manager and Google Analytics? Is there a Google Analytics property?
13. Do most customers write to you in English, Urdu or Roman Urdu?
