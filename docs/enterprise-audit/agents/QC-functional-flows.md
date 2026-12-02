# Functional flow testing: does every button, menu and form work?

Agent QC, Chief Auditor QC. Tested 2 December 2026 on the local copy of the public site (http://127.0.0.1:8188). Nothing was clicked or submitted on the live site.

## The short version

- **The basics work.** No broken link on 168 pages, no script errors, menus, filters, question lists, the trip planner and the Track messages all behave.
- **The failures are at the moment a customer sends a booking.** Three are new in this report:
  1. A file of the wrong kind gets a green tick and is then thrown away, or saved empty, when the booking is sent. The customer is told "your documents are with our team". (AQC-01)
  2. If the connection stalls, "Booking received!" and a made-up reference stay on screen for good. Nothing is saved and nothing says so. (AQC-02)
  3. On all 19 visa application pages the "Copy" buttons beside the bank details do nothing: 228 dead buttons at the payment step. (AQC-03)
- 62 checks were run: 36 passed, 25 failed, 1 is a feature that was never built. Of the 25 failures, 12 are problems colleagues had already reported and 13 belong to the issues in this report; the table below gives the issue number for each.

## What I looked at

- Local copy http://127.0.0.1:8188 only, Playwright, 390 x 844 and 1440 x 900 (booking and visa forms also at 320 and 360), Tag Manager blocked, every request to another host blocked and logged
- Header menu, phone menu, bottom bar, footer links on 167 pages, enquiry panel, install panel
- Home enquiry form and enquiry panel from 3 pages; contact form; hotel, flight, group-ticket and transport forms
- Package page to booking form: every field, 14 input sets, 15 test files (wrong type, oversized, exact limit, empty), bank transfer and cash, result screen, PDF, reload, double tap
- Visa application on /apply-visa/uae and /apply-visa/oman, and the Umrah visa form on /visas/saudi-arabia-umrah
- Saved path of the booking and visa forms, simulated in the browser with the test hook in mf-firebase.js (slow save, failed save, save that never finishes, wrong-type files, tour booking)
- /plan wizard, /track (lookup blocked locally, plus faked server answers), /account, /travel-assistant, package filters, FAQ accordions
- Unknown addresses, addresses with ?utm_source=, the 404 page and its links, browser Back with a panel open, JavaScript switched off on 13 pages
- All 168 pages opened once for script errors, visible error text at load and rendered link targets
- Source read for the live path: main.js, group-c.js, group-e.js, group-g.js, mf-config.js, mf-firebase.js, mf-booking.js, mf-visa.js, mf-plan.js, mf-enquiry.js, mf-track.js, mf-production-config.js

How the "saved" path was tested without touching the database: the site contains a test hook (mf-firebase.js line 40). My scripts used it to stand in for the database inside the test browser, so I could watch what the customer sees when a save is slow, fails, or never finishes. Nothing left the browser.

## What is working (keep it)

- **No broken internal link anywhere, and unknown addresses return a real 'not found'.** t02_sweep.cjs: 129 link targets rendered across 168 pages, 0 broken. /book/does-not-exist, /apply-visa/italy, /news/anything and /services/nope all return 404 with the site's own page, whose 9 internal links all work (out/t12_edge.json).
- **No script errors on any page.** All 168 pages opened at 390 px: 0 page errors (out/t02_sweep.json); evidence/SWEEP.md lists one console line only, the 404 page reporting its own 404 status. The 'failed to load' lines in my logs are my own blocking of Tag Manager.
- **Phone menu, bottom bar and both panels open and close reliably.** t01_chrome.cjs: menu closes by button, Escape and link; enquiry panel closes by backdrop, drag, Close and Escape and locks the page behind it; bottom-bar targets are 75 x 56 px and highlight the current page.
- **Booking form validation that exists is clear and on screen.** Empty step 1 shows both messages inside the visible screen at both widths (out/t07_booking_sim.json, emptySubmit). The 600 KB limit is exact: 614,400 bytes accepted, 614,401 refused. 'Send documents on WhatsApp instead' and 'Cash at our Lahore office' both remove the matching requirement correctly.
- **Bank-detail Copy buttons work on the booking pages and the Umrah visa page.** t14_copy.cjs: on /book/umrah-executive-10 and /visas/saudi-arabia-umrah the account number reached the clipboard and the button changed to 'Copied' at both widths.
- **When the save succeeds it writes exactly what the staff console expects.** Simulated save (out/t07_booking_sim.json): one booking record with package, phone, travellers 2, total PKR 570,000, status 'paymentReview', then one record per document with its title and file name; the visa form adds a 'Documents via WhatsApp' marker when that box is ticked (out/t10_visa_sim_umrah.json).
- **A double tap on Submit cannot create two bookings.** t07_booking_sim.cjs double-click test: one result screen; main.js replaces the form with the result at once (line 415) and mf-booking.js disables the button while saving (line 146).
- **Track gives a different, plain message for each outcome and never shows a made-up status.** t11_rest.cjs with faked server answers: 'No request found…', 'Too many lookups…', 'Tracking is unavailable right now…', each with a WhatsApp button; a found request draws the 6-stage timeline. The lookup has a 12-second time limit (mf-track.js line 69).
- **Trip planner works end to end.** t11_rest.cjs at both widths: six steps, Continue enabled only when the step is answered, adults limited to 1-30 and children to 0-30, final message lists every answer and the WhatsApp link carries it.
- **Package filters, search, sort and the empty state work (except the city chips, A03-15).** out/t11_rest.json filters: 'Under PKR 300,000' shows 5 of 10, '13+ nights' shows 1, search 'baku' shows 1, 'zzzz' shows the empty state and 'clear' restores 10.
- **FAQ and itinerary rows open by tap and by keyboard.** t11_rest.cjs on /faqs (24 rows), / (3) and /visas/uae (4), t05_package.cjs on the package page: each toggles on click and on Enter; rows are 44-56 px tall.
- **The site still reads, and still shows phone and WhatsApp links, with JavaScript off.** out/t12_edge.json noJs: all 13 pages show heading and text, 1-20 WhatsApp links and 2-3 phone links; /umrah-packages has its 10 packages in the HTML; the package page shows name, price and Book link.

## What is wrong (verified)

### AQC-01 — Files of the wrong kind get a green tick, then are thrown away or saved empty when the booking is sent

**Severity:** High · **Effort:** M · **Approval:** owner-content · **Where:** /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7 and all 19 /apply-visa/<country> pages (document and receipt uploads)

**What happens today.** A customer who picks the wrong kind of file sees a green tick. If it is a document, the booking is saved without it and the customer is told the documents arrived. If it is the bank receipt, the booking form silently returns to the top of the payment step, and the visa form shows 'Application received!' with a reference next to 'Could not submit'.

**Why it matters.** Staff open a booking marked 'payment under review' and find no passport, no CNIC or an empty receipt, while the customer believes everything was sent. That is a phone call to chase papers on every such booking, and an argument about whether the receipt was sent. The customer with the wrong receipt taps Submit again and again with no visible answer, or leaves with a reference number that was never saved.

**How I know.** Local copy http://127.0.0.1:8188, 390 px and 1440 px, scripts t06_booking.cjs, t07_booking_sim.cjs, t09_visa.cjs, t13_sim2.cjs in the QC scratch folder. 1) Choosing a file: a Word file (.docx), a text file (.txt), a program (.exe), an iPhone-format photo (.heic) and an empty 0-byte .jpg were each shown as accepted, e.g. '✓ wrong-type-program.exe (30 KB)', '✓ iphone-photo.heic (200 KB)', '✓ empty-zero-bytes.jpg (0 KB)'. Only size is checked at this point (main.js line 241; group-e.js line 9). 2) Saved path, simulated with the site's own test hook (mf-firebase.js line 40; nothing left the browser): with .exe, .heic and .docx as the three documents and a good receipt, the booking record was written but 0 of 3 document records were (1 write instead of 4), and the screen still said 'Booking received!' and 'Your payment and documents are with our verification team'. The cause is mf-booking.js line 163 and mf-visa.js line 148: a document that fails the type check is dropped with no message. 3) A wrong-kind RECEIPT on the booking form: the page jumped back to the top of step 3; the message 'Could not submit — please try WhatsApp.' was 3,118 px down the page with the screen at 29 px (phone) and 2,737 px down (desktop), so nothing visible changed (screenshot shots/t07-mobile-book-wrong-type-receipt-after-submit-viewport.png). The useful message that exists in the code, 'Please choose a photo (PNG/JPG/WebP) or a PDF.' (mf-config.js line 144), is never shown. 4) A wrong-kind receipt on /apply-visa/uae: the result screen kept 'Application received!', reference MF-REQ-261202-9169, three green ticks and 'Track this application', with one grey line reading 'Could not submit — please try WhatsApp.' (screenshot shots/t09-mobile-applyvisa-wrong-type-receipt-result.png). 5) The empty 0-byte receipt was saved as an empty receipt ('data:image/jpeg;base64,' and nothing after it) on a booking marked 'paymentReview' (out/t13_sim2.json). The visa pages invite the problem: their upload boxes accept every image type (accept="image/*,.pdf"), while the save step allows only PNG, JPG, WebP and PDF. Not measured: what a real iPhone hands over from its photo library (it often converts to JPG; from the Files app it does not).

**Fix.** 1) Check the file when it is chosen, with the same list the save step uses (mf-config.js lines 49-50): refuse a wrong kind or an empty file there and show the message that already exists, 'Please choose a photo (PNG/JPG/WebP) or a PDF.', under that upload box. No tick for a refused file. 2) Make the visa upload boxes ask for the same types as the booking boxes (.png,.jpg,.jpeg,.webp,.pdf). 3) At save time never drop a document silently: if one fails, save a note on the booking ('CNIC not received') and tell the customer which one to send on WhatsApp. 4) Show any submit error next to the Submit button and scroll to it; on the visa form go back to the payment step instead of showing 'Application received!'. 5) If the owner wants iPhone HEIC photos accepted, the shrink-in-the-browser step proposed in A03-08 and A15-08 also converts them to JPG, which removes this case.

### AQC-02 — No time limit on saving: on a stalled connection 'Booking received!' and a made-up reference stay on screen for good

**Severity:** High · **Effort:** M · **Approval:** owner-content · **Where:** Booking form (3 /book pages) and visa application form (19 /apply-visa pages): the step after 'Submit'

**What happens today.** The result screen appears at once with a reference invented in the browser. The real save runs behind it with no time limit and no sign that it is still running. If the connection drops, or the customer taps 'Back to home' or closes the tab during the upload, nothing is saved and nothing tells them.

**Why it matters.** Customers in Pakistan book on mobile data. A customer who has just transferred money leaves with a reference that does not exist; the office has no record. Fixing A05-02 alone (show the result only after the save) would turn this into an endless wait, so the time limit has to be part of that fix.

**How I know.** Adds the stalled-connection case to A05-02, A15-02 and A03-02 (success shown before the save). Simulated on the local copy with the site's test hook (mf-firebase.js line 40), script t13_sim2.cjs, save made to never finish: 1 second after Submit the phone showed 'Booking received!', reference MF-REQ-261202-7700 and 'Your payment and documents are with our verification team'; 30 seconds later the screen was identical, nothing had been saved (0 writes), and no 'saving' or 'please wait' wording was on screen (out/t13_sim2.json, screenshot shots/t13-mobile-book-save-never-completes-after-30s.png). With a slow save (4 seconds per record, t07_booking_sim.cjs): success screen at 0.4 s, booking written at about 4 s, documents finished and reference changed from …-7465 to …-8063 at 8.7 s. The code has no timer on the save (mf-booking.js lines 141-200, mf-visa.js lines 103-181), although the Track page does have one (12 seconds, mf-track.js line 69). Up to four files of 600 KB each are sent as text inside the records, about 3.2 MB to upload on mobile data. Not exercised: the real database library. Google documents that it keeps a write waiting while the phone is offline rather than failing it, which is the case simulated here.

**Fix.** As part of the A05-02 fix: after Submit show 'Sending your booking… keep this page open' with the button disabled; show 'Booking received' and the reference only when the booking record is confirmed saved. If the save has not finished after about 30 seconds, stop and show, next to the button: 'We could not send this. Your details are still here. Try again, or send them on WhatsApp' with a WhatsApp button that carries the package, travellers and number. Warn before the page is closed while a save is running. Keep what was typed so 'Try again' needs one tap.

### AQC-03 — All 228 'Copy' buttons for the bank details on the 19 visa application pages do nothing

**Severity:** Medium · **Effort:** S · **Approval:** none · **Where:** All 19 /apply-visa/<country> pages, payment step ('Bank transfer now'): 12 Copy buttons per page

**What happens today.** On the visa payment step each account title, account number and IBAN has a Copy button. Tapping it does nothing and gives no feedback.

**Why it matters.** This is the moment the customer moves to their banking app. A dead Copy button means typing an account number of up to 14 digits or a 24-character IBAN by hand on a phone, which is slow and invites a mistyped transfer. A button that does nothing at the payment step also looks careless. These 19 pages have no links to them today (A15-10, A07-02), so few visitors hit this now; colleagues recommend linking them, and this should be fixed first.

**How I know.** Local copy, 390 px and 1440 px, scripts t09_visa.cjs and t14_copy.cjs (clipboard permission granted to the test browser). On /apply-visa/uae, /apply-visa/turkey and /apply-visa/oman, tapping 'Copy' beside the account number left the clipboard unchanged and the button still read 'Copy'. The same tap on /book/umrah-executive-10 and on /visas/saudi-arabia-umrah copied the account number and the button changed to 'Copied'. Cause: the visa application pages give the buttons the class 'copy' (12 on each of the 19 pages, counted with grep), and the only click handler on the site looks for 'copy-btn' (main.js line 317). No other script handles '.copy'.

**Fix.** One-line fix: make the handler in main.js match both names (closest('.copy-btn, .copy')), or rename the class in the 19 pages to 'copy-btn'. Then repeat test t14_copy.cjs: every button must put the value on the clipboard and show 'Copied'.

### AQC-04 — Choosing a tour in the booking form's Package list moves the visitor to an address that does not exist

**Severity:** Medium · **Effort:** S · **Approval:** owner-decision · **Where:** Package list (#bkPkg) on /book/umrah-economy-15, /book/umrah-executive-10, /book/umrah-vip-7; the 7 addresses /book/<tour>

**What happens today.** A visitor can switch the booking form to any of 7 tours. The form works and would save a tour booking, but the address now points to a missing page: refresh, 'share this page', a bookmark, or coming back from WhatsApp after the browser reloads the tab all give 'Page not found'.

**Why it matters.** The form asks the visitor to leave the page (bank app, WhatsApp) and come back. On a phone the browser often reloads the tab on return, and the customer lands on an error page mid-booking. It is also an unplanned sales route: tours are sold by WhatsApp everywhere else on the site and have no dates (A01-18), yet here they can be 'booked' with a receipt.

**How I know.** Local copy, scripts t06_booking.cjs, t12_edge.cjs, t13_sim2.cjs. The Package list on each booking page offers 10 choices: 3 Umrah packages and 7 tours. Choosing 'Baku Tour' changed the address bar to /book/baku-tour (main.js line 424) while the page title and canonical link still said Economy Umrah. A plain request for each of the 7 tour addresses returned 404 (out/t12_edge.json, bookSelectTargets): baku-tour, 4-countries-tour, turkey-tour, dubai-tour, maldives-honeymoon, malaysia-tour, thailand-tour. Reloading the page showed 'Page not found.' and everything typed was gone (screenshot shots/t13-mobile-book-tour-after-reload-404.png). Meanwhile the form itself accepts the tour: in the simulated save a booking for 'Baku Tour', PKR 240,000, department 'tours', was written (out/t13_sim2.json). A05-15 mentions the 404 in passing and A05-23 proposes real tour booking pages; this issue is the defect as a visitor meets it.

**Fix.** Owner decides which: (a) tours are not booked online yet: remove the 7 tours from the Package list (safest, 10 minutes); or (b) tours may be booked online: create the 7 /book/<tour> pages as A05-23 proposes, and link them from the tour pages. In both cases stop changing the address to a page that is not there (main.js line 424) unless that page exists, and keep the title in step with the chosen package.

### AQC-05 — Booking and visa forms accept and save values that cannot be right: 1.5 travellers, 1,000 travellers, phone 0000000000

**Severity:** Medium · **Effort:** S · **Approval:** owner-content · **Where:** Step 1 of the booking form (3 /book pages) and of the visa application form (19 /apply-visa pages)

**What happens today.** The WhatsApp number is the only way to reach the customer (there is no name field; the number is also saved as the customer's name). Any text with ten digits in it passes. Traveller counts are not checked for whole numbers or a sensible upper limit, and the visa form changes the number without saying so.

**Why it matters.** A booking with a number nobody can call is a lost customer who may already have paid. A mistyped number is far more common than a false one, and nothing helps the customer catch it. Text saved in the phone field also breaks 'track by phone number', which matches on the last nine digits. Junk bookings cost staff time.

**How I know.** Local copy, 14 input sets on the booking form and 10 on the visa form, at both widths (t06_booking.cjs, t09_visa.cjs; out/t06_booking.json, out/t09_visa.json), and one simulated save (out/t13_sim2.json). Booking form: travellers '1.5' was accepted and priced as 1; '1000' was accepted and the summary showed 'Total payable PKR 285,000,000'; WhatsApp number '0000000000' and '1234567890' were accepted; '03001234567 call after 6pm' was accepted whole; email 'not-an-email' and 'a@b' were accepted. The rule is only 'at least 10 digits somewhere in the text' (main.js line 236). In the simulated save the record held customerName '0000000000', phone '0000000000', email 'not-an-email', travelers 1. Visa form: travellers '0', '-3' and blank silently became 1, and '250' silently became 99 ('Total for 99 travelers: PKR 2,673,000'); no message in any case (group-e.js line 151). The visa form does check the email ('Enter a valid email'); the booking form does not. Correctly refused: an empty number and 'abc' on both forms, '12345' and '030012345' on the booking form. The visa form also accepted '0000000000'. A03-16 and A15-13 cover the separate, stricter rule on the hotel, flight, group and transport forms.

**Fix.** Use one phone rule on every form (the same one A03-16 asks for): accept 03XXXXXXXXX, +92 / 92 / 0092 3XXXXXXXXX, and overseas numbers with a + and 8 to 15 digits; refuse letters and all-same-digit numbers; save digits only; show the number back on the result screen ('We will WhatsApp you on 0300 1234567'). Travellers: whole numbers only, 1 to a limit the owner sets (for example 50), with a message instead of a silent change. Booking email: the same check the visa form already has. These are messages on existing fields, no layout change.

### AQC-08 — Five small interaction defects: menu stays open on an outside tap, stale enquiry message, planner step scrolled out of view

**Severity:** Low · **Effort:** S · **Approval:** owner-visual · **Where:** Phone menu and enquiry panel on all pages; home enquiry form; /plan on phones

**What happens today.** Each of these works 'mostly': the control responds, but leaves the visitor with a wrong or hidden state.

**Why it matters.** The stale message matters most: a visitor who changes their mind and taps the green button sends the office a WhatsApp asking for the wrong service. The planner jump hides the 'Plan received' confirmation on a phone.

**How I know.** Local copy, t01_chrome.cjs, t04_enquiry.cjs, t11_rest.cjs. 1) Phone menu: tapping the page outside the open menu left it open (out/t01_chrome.json, menuAfterOutsideTap.open true); it closes with the menu button, Escape or a link. 2) After 'Install the app' is tapped in the menu, the menu closes but its button is still labelled 'Close menu' for screen readers (main.js line 48 resets one attribute, not the label). 3) Home form and enquiry panel: after 'Check options', changing the service left the old summary and the old WhatsApp message in place (select said 'Umrah visa only', summary and button still said 'Air ticket · 21 days'); reopening the panel later still shows the previous answer (out/t04_enquiry.json). 4) /plan at 390 px: after each 'Continue' the page does not move, so the new step's heading sat 162 px above the top of the screen and the final 'Plan received' heading 184 px above it (out/t11_rest.json, plan.step2.headTop -162, plan.done.top -184); at 1440 px the heading was on screen (83 px). 5) /track: tapping 'Check status' with an empty box does nothing at all, not even the 'enter a reference' message that is in the page (also noted in A03-09).

**Fix.** 1) Close the phone menu when the page behind it is tapped. 2) Reset the button label to 'Open menu' wherever the menu is closed. 3) Hide the result box as soon as any of the three choices changes, and clear it when the panel is closed. 4) In the planner, after each step change scroll the new step's heading to just below the header. 5) On Track, show the existing 'enter a reference' message on an empty tap.

### AQC-09 — If the page script does not load, the menu button and every form go dead with no message (content and phone links still show)

**Severity:** Low · **Effort:** S · **Approval:** owner-content · **Where:** All pages: phone menu button; forms on /, /contact, /hotels, /flights, /group-tickets, /transport, /plan, /track, /book/*, /apply-visa/*

**What happens today.** The site reads fine without its script, but every button that needs it fails silently.

**Why it matters.** A visitor on a poor connection taps 'Check options' or 'Continue', nothing happens, and they assume the site is broken. Low frequency, so low severity.

**How I know.** Local copy with JavaScript switched off, 390 px, 13 pages (t12_edge.cjs, out/t12_edge.json, screenshots shots/t12-nojs-mobile-*.png). Good: every page showed its heading and text, 1 to 20 WhatsApp links and 2 to 3 phone links; the bottom bar worked; /umrah-packages still listed its 10 packages; the package page showed name, price and the Book link. Not good: the menu button did nothing; the home enquiry form reloaded the page as /?service=Umrah+package&duration=15+days&city=Lahore with no answer; the booking page showed step 1 only, 'Continue' did nothing, and no bank details appeared (0 bank cards, they are drawn by script); the planner's first 'Continue' stays greyed out for good, the visa form's 'Continue' does nothing and Track just reloads the page. The only <noscript> block on any page is the Tag Manager frame (index.html line 90), so the visitor is told nothing. Few people switch JavaScript off; the realistic case is main.js failing to arrive on a weak connection.

**Fix.** Add one short <noscript> line near the top of each form: 'This form needs JavaScript. Message us on WhatsApp or call +92 325 7359610', with the links. Give the home and panel forms a real fallback destination (the WhatsApp link) so a plain submit still goes somewhere useful. Keep the static content exactly as it is.

### How to reproduce each failure (on the local copy only)

- **AQC-01, wrong-kind document.** Open /book/umrah-economy-15. Step 1: 2 travellers, number 0300 1234567, Continue. Step 2: choose a .docx or .heic file in any box. Result: a green tick and the file name. Continue is allowed once all three boxes have a file.
- **AQC-01, wrong-kind receipt (booking).** Reach step 3 with any files, attach a .txt file as the receipt, tap "Submit booking". Result on the live path: the page returns to the top of step 3; the error is at the very bottom of the step, about 3,100 px down.
- **AQC-01, wrong-kind receipt (visa).** Open /apply-visa/uae, step 1 with a valid number, step 2 tick "Send documents on WhatsApp instead", step 3 choose "Bank transfer now", attach a .docx, Submit. Result: "Application received!" with a reference and, underneath, "Could not submit — please try WhatsApp."
- **AQC-02.** Same as a normal booking, with the connection cut at the moment of Submit (on staging: aeroplane mode). Result: "Booking received!" stays; nothing arrives in the console.
- **AQC-03.** Open /apply-visa/turkey, go to step 3, choose "Bank transfer now", tap any "Copy". Paste into a note: nothing new is pasted.
- **AQC-04.** Open /book/umrah-economy-15, change "Package" to "Baku Tour", look at the address bar (/book/baku-tour), refresh. Result: "Page not found."
- **AQC-05.** Open /book/umrah-economy-15, type 1000 travellers and number 0000000000, Continue. Result: step 2 opens; the summary shows PKR 285,000,000.
- **AQC-08.** Phone width: open the menu and tap the page behind it (menu stays). Home page: tap "Check options", then change the service (old message stays). /plan: choose a trip type and tap Continue (the next heading is above the screen).
- **AQC-09.** Switch JavaScript off in the browser settings, open the home page, tap the menu button and "Check options".

## What I recommend

### AQC-06 — Result screens make the customer retype an 18-character reference on Track; a link that carries it is ignored

**Severity:** Medium · **Effort:** S · **Approval:** owner-visual · **Where:** /track; result screen of the 19 /apply-visa pages ('Track this application'); result screen of the 3 /book pages (no Track link at all)

**What happens today.** After applying, the customer must copy or remember MF-REQ-261202-1234, open Track and type it in. Booking customers are not pointed to Track at all.

**Why it matters.** Track is in the main menu and the phone bottom bar, so customers will use it. Each retyped code is a chance of 'No request found' and an anxious WhatsApp message asking whether the booking exists.

**How I know.** Local copy, t12_edge.cjs: opening /track?ref=MF-REQ-261202-1234 returned 200 but the reference box stayed empty and no lookup ran; the Track script reads only what is typed (mf-track.js line 185). The visa result screen links to plain /track (apply-visa/uae/index.html line 239) and says 'quote it on WhatsApp or on the Track page'. The booking result screen has 'Chat with us now', 'Download Booking PDF' and 'Back to home' but no Track link (out/t06_booking.json, done.trackLink false). Whether a fresh booking reference is found by Track at all is the open question A03-28; the code that copies bookings into the tracker exists in this repository (functions/booking-track-mirror.js, called from server/triggers.js line 452) but I could not confirm it is running on the live server.

**Fix.** Only after A03-28 is answered (does a new reference appear on Track?): make the result-screen button link to /track?ref=<the saved reference>, let the Track page read ?ref= and look it up on arrival, and add the same button to the booking result screen. If new references are NOT found by Track, remove 'or on the Track page' and the Track button from the result screens until they are.

### AQC-07 — Turn this test run into a 20-minute release check, and test the real save on staging before each change to the forms

**Severity:** Medium · **Effort:** M · **Approval:** none · **Where:** Release process for the public site; the 18 test scripts in the QC scratch folder (t01 to t14)

**What happens today.** Changes to the forms go live without a repeatable test. The only way to try the real save today is on the live site, where it writes a real booking into the production database.

**Why it matters.** Three of the defects in this report (dead Copy buttons, discarded files, the missing tour pages) would have been caught by a ten-minute scripted pass before release.

**How I know.** A05-09 and A05-11 record that the public site has no automated checks and no staging site. This run produced 18 Playwright scripts that exercise 62 checks at 390 px and 1440 px against a local copy (QC scratch folder: t01_chrome.cjs … t14_copy.cjs, results in out/*.json, 125 screenshots in shots/). The saved path was exercised without touching any database by using the hook the site already contains: if window.__MF_FIREBASE_STUB__ exists, saves go to it (mf-firebase.js line 40). What could NOT be exercised from here, because it needs the real database or a real phone: a real save and what the staff console then shows; whether a new reference appears on Track; the database's own rules and size limits with real 600 KB files; real iPhone and Android file pickers and cameras; WhatsApp actually opening with the prepared message; Android's Back button and 'Add to Home screen'; behaviour on a real slow mobile connection.

**Fix.** 1) Move the 18 scripts into the site repository (a tests/ folder that nginx does not serve) and run them before every release; they need only Node and the local copy. 2) When the staging site from A05-11 exists (staging host with the staging database, which mf-staging-config.js already anticipates), run this short manual list there on a real Android phone and a real iPhone: book Economy Umrah with three phone photos and a receipt; apply for a UAE visa choosing 'decide with our team'; then check the record and files in the staging console, type the reference into Track, switch the phone to aeroplane mode at Submit, and press Back at each step. 3) If one live test is ever unavoidable, agree it with the owner first, use the word TEST in the email field and delete the record in the console straight after. Never test by submitting on the live site otherwise.

## Opportunities

None from this lane. Colleagues have listed the growth ideas (for example A05-23, online booking pages for the seven tours, which AQC-04 depends on).

## Test matrix

Viewport is the screen width in pixels. "390 + 1440" means the check was run at both and gave the same result. Screenshots are in the QC scratch folder: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/QC`

| # | Flow | Viewport | Steps | Expected | Actual | Result | Screenshot |
|---|---|---|---|---|---|---|---|
| 1 | Header menu (desktop) | 1440 | Click each of the 5 header links | Each opens its page | All 5 open the right page; header stays fixed at the top | **PASS** | `shots/t01-desktop-header.png` |
| 2 | Phone menu: open, close, Escape, link | 390 | Tap menu button; tap again; open, press Escape; open, tap 'Visas' | Opens; closes; closes; goes to /visas | All as expected; button state 'expanded' updates | **PASS** | `shots/t01-mobile-menu-open.png` |
| 3 | Phone menu: tap outside | 390 | Open menu, tap the page behind it | Menu closes | Menu stays open | **FAIL (AQC-08)** |  |
| 4 | Phone menu: 'Install the app' | 390 | Open menu, tap 'Install the app' | Menu closes, install panel opens | As expected; menu button still labelled 'Close menu' | **PASS with defect (AQC-08)** | `shots/t01-mobile-install-sheet.png` |
| 5 | Bottom bar | 390 | Tap Home, Packages, Track, Contact | Each opens its page and is highlighted | As expected; each target 75 x 56 px, Enquire 60 x 60 px | **PASS** |  |
| 6 | Bottom bar on package pages | 390 | Open /package/umrah-economy-15, tap where 'Track' sits | Track opens | The price bar covers the bottom bar; the tap opened /book/umrah-economy-15 | **FAIL (see A03-14)** | `shots/t12-mobile-package-bottom-bars.png` |
| 7 | Footer links | 390 + 1440 | Read the footer of all 167 pages; request every link | Same links everywhere, none broken | One identical set of 12 links on 167 pages; all internal targets 200 | **PASS** | `shots/t05c-mobile-home-footer.png` |
| 8 | Every link on every page | 390 | Collect all internal links rendered on 168 pages; request each | No broken link | 129 different targets, 0 broken | **PASS** |  |
| 9 | Skip link | 390 + 1440 | Press Tab on arrival | A 'skip to content' link | None; first stop is the phone number (see A03-22) | **FAIL (A03-22)** |  |
| 10 | Enquiry panel: open and close | 390 | Tap Enquire; close by backdrop, drag down, Close, Escape | Opens; each way closes it | All four work; page behind is locked while open | **PASS** | `shots/t01-mobile-enquiry-sheet.png` |
| 11 | Enquiry panel: browser Back | 390 | Open panel, press Back | Panel closes | Browser leaves the page (see A03-23) | **FAIL (A03-23)** | `shots/t01-mobile-after-back-with-sheet.png` |
| 12 | Enquiry panel: submit | 390 | Choose 'Visit visa', tap 'Check options' on /, /visas/uae and the 404 page | Summary and WhatsApp button | Summary and a WhatsApp link with the full message, both on screen; nothing saved (see A15-05) | **PASS (works as built)** | `shots/t04-mobile-sheet-result-home.png` |
| 13 | Home enquiry form | 390 + 1440 | Submit defaults; change choices; submit twice | Summary, WhatsApp link, one result | Works; one result box; result on screen at both sizes; no network request (nothing saved, see A01-02) | **PASS (works as built)** | `shots/t04-mobile-home-form-after-submit.png` |
| 14 | Home enquiry form: change after submit | 390 + 1440 | Submit, then change the service | Old answer cleared | Old summary and old WhatsApp message stay | **FAIL (AQC-08)** |  |
| 15 | Package page | 390 + 1440 | Open /package/umrah-economy-15; tap Book, sticky Enquire, itinerary rows | Book opens /book/umrah-economy-15; rows open and close | All 4 Book buttons go to the booking page; rows work by tap and keyboard | **PASS** | `shots/t05-mobile-_package_umrah-economy-15-first-screen.png` |
| 16 | Booking step 1: empty | 390 + 1440 | Clear travellers and number, Continue | Messages under both fields | 'Enter how many travelers (1 or more)' and 'Valid WhatsApp number required', both on screen | **PASS** | `shots/t07-mobile-book-empty-submit-viewport.png` |
| 17 | Booking step 1: bad input | 390 + 1440 | 14 input sets | Wrong values refused | Refused: 0, -2, abc, 12345. Accepted: 1.5, 1000, 0000000000, text with digits, not-an-email | **FAIL (AQC-05)** |  |
| 18 | Booking step 1: package list | 390 + 1440 | Choose 'Baku Tour', reload | Page still works | Address becomes /book/baku-tour; reload gives 'Page not found' | **FAIL (AQC-04)** | `shots/t06-mobile-book-tour-url-after-reload.png` |
| 19 | Booking step 2: no files | 390 + 1440 | Continue with nothing chosen | Message | 'Please upload all required documents (3 remaining).' | **PASS** |  |
| 20 | Booking step 2: oversized file | 390 + 1440 | Choose 700 KB, 3 MB, 600 KB + 1 byte, exactly 600 KB | Over 600 KB refused | Refused with 'File too large (max 600 KB)…'; exactly 600 KB accepted (limit itself: see A15-08, A03-08) | **PASS (limit works as built)** | `shots/t07-mobile-book-oversized-viewport.png` |
| 21 | Booking step 2: wrong file type | 390 + 1440 | Choose .txt, .docx, .exe, .heic, empty .jpg | Refused with a reason | All shown with a green tick | **FAIL (AQC-01)** | `shots/t07-mobile-book-wrong-type-doc-accepted-viewport.png` |
| 22 | Booking step 2: 'Send documents on WhatsApp instead' | 390 + 1440 | Tap it, Continue | WhatsApp opens; step 3 allowed | WhatsApp link opened with the right message; note shown; step 3 opens | **PASS** |  |
| 23 | Booking step 2: width | 320-390 | Open step 2 on narrow phones | No sideways scroll | Form 4 px (390), 26 px (360), 66 px (320) wider than the screen (see A03-13) | **FAIL (A03-13)** | `shots/t08b-mobile390-book-step2-real-fonts.png` |
| 24 | Booking step 3: bank details and Copy | 390 + 1440 | Tap Copy beside an account number | Number copied, 'Copied' shown | Copied; 12 buttons; 4 accounts listed | **PASS** | `shots/t06-mobile-book-step3.png` |
| 25 | Booking step 3: no receipt / oversized receipt | 390 + 1440 | Submit without, then with 700 KB | Message | 'Please attach your bank transfer receipt.' / 'File too large…' | **PASS** | `shots/t06-mobile-book-step3-no-receipt.png` |
| 26 | Booking step 3: wrong-type receipt | 390 + 1440 | Attach .txt, Submit | Clear message at the button | Page returns to top of step 3; message is 3,118 px down, off screen | **FAIL (AQC-01)** | `shots/t07-mobile-book-wrong-type-receipt-after-submit-viewport.png` |
| 27 | Booking: cash at office | 390 + 1440 | Choose cash, Submit | No receipt needed; cash wording | Bank box hidden; result says to quote the reference on WhatsApp | **PASS** | `shots/t06-mobile-book-done-cash.png` |
| 28 | Booking result screen (local, save dormant) | 390 + 1440 | Complete with good files | Result, reference, next steps | 'Booking received!', MF-REQ-261202-NNNN, amount, WhatsApp button with the reference, PDF button; Copy button works; tapping the number selects but does not copy (A03-26); PDF ends 'Preview copy - not a live booking.' (A05-15) | **PASS with known defects** | `shots/t06-mobile-book-done.png` |
| 29 | Booking: saved path, slow (simulated) | 390 | Test hook, 4 s per record | Result only after save | Result at 0.4 s; saved at 4 s; reference changed at 8.7 s (A05-02) | **FAIL (A05-02)** | `shots/t07-sim-saved_slow-1-right-after-submit.png` |
| 30 | Booking: save fails (simulated) | 390 | Test hook, save rejected | Visible error, data kept | Result screen for 4 s, then back to form; error off screen (A15-02) | **FAIL (A15-02)** | `shots/t07-sim-failed_slow-2-final.png` |
| 31 | Booking: save never finishes (simulated) | 390 | Test hook, save hangs 30 s | Timeout and a way forward | 'Booking received!' unchanged after 30 s, nothing saved | **FAIL (AQC-02)** | `shots/t13-mobile-book-save-never-completes-after-30s.png` |
| 32 | Booking: wrong-type documents, saved path (simulated) | 390 | Test hook; .exe, .heic, .docx as documents | Refused, or customer told | Booking saved with 0 of 3 documents; screen says documents received | **FAIL (AQC-01)** | `shots/t07-sim-saved_wrongtype_docs-2-final.png` |
| 33 | Booking: double tap on Submit | 390 + 1440 | Double-click Submit | One booking | One result screen; the form is replaced at once and the button is disabled while saving | **PASS** | `shots/t07-mobile-book-after-double-click.png` |
| 34 | Booking: reload on result screen | 390 + 1440 | Reload | Something sensible | Empty form at step 1; reference gone (see A15-18) | **FAIL (A15-18)** |  |
| 35 | Visa application /apply-visa/uae: step 1 | 390 + 1440 | Empty; bad inputs | Messages | Number and email checked with messages; travellers 0, -3, blank become 1 and 250 becomes 99 silently | **PASS with defect (AQC-05)** | `shots/t09-mobile-applyvisa-step1-empty.png` |
| 36 | Visa application: step 2 before any file | 390 + 1440 | Arrive on step 2 | No errors yet | 'This file is larger than 600 KB' shown under all 5 boxes (see A15-11, A03-09) | **FAIL (A15-11)** | `shots/t09-mobile-applyvisa-step2-untouched.png` |
| 37 | Visa application: files | 390 + 1440 | Choose .exe, .heic, 700 KB, good .jpg | Wrong ones refused | 700 KB refused; .exe and .heic ticked | **FAIL (AQC-01)** |  |
| 38 | Visa application: step 3 options | 390 + 1440 | Tap each of 3 payment options | Bank box only for 'Bank transfer now' | As expected; receipt required only for bank transfer | **PASS** | `shots/t09-mobile-applyvisa-step3-default.png` |
| 39 | Visa application: Copy bank details | 390 + 1440 | Tap Copy beside account number (uae, turkey, oman) | Copied | Nothing copied, button unchanged | **FAIL (AQC-03)** | `shots/t09-mobile-applyvisa-step3-bank-copy-clicked.png` |
| 40 | Visa application: wrong-type receipt | 390 + 1440 | Attach .docx, Submit | Clear error | 'Application received!' with reference and 'Could not submit' together | **FAIL (AQC-01)** | `shots/t09-mobile-applyvisa-wrong-type-receipt-result.png` |
| 41 | Visa application: result | 390 + 1440 | Complete with 'decide with our team' | Result, reference, next steps | 'Application received!', reference, fee line, WhatsApp and Track buttons | **PASS (local path)** | `shots/t09-mobile-applyvisa-done.png` |
| 42 | Visa application: second country (/apply-visa/oman) | 390 + 1440 | Complete | Works without a price list | Fee 'On enquiry'; 3 documents; result shown | **PASS** |  |
| 43 | Umrah visa form (/visas/saudi-arabia-umrah) | 390 + 1440 | Empty submit; files; complete | Messages; a save | No message on empty number (A03-09); result shows a reference; no save script on the page (A01-01) | **FAIL (A01-01)** | `shots/t10-mobile-umrahvisa-done.png` |
| 44 | Trip planner /plan | 390 + 1440 | 6 steps; counters; bad name and number; submit | Each step gated; summary; WhatsApp | Works; adults 1-30, children 0-30; needs a name and 7 digits; 'Plan received' with full message; local copy saves nothing and says so in a 'Preview' note (A18-12) | **PASS** | `shots/t11-mobile-plan-done.png` |
| 45 | Trip planner: step position on phone | 390 | Tap Continue | New step heading visible | Heading 162-184 px above the screen | **FAIL (AQC-08)** |  |
| 46 | Track: empty | 390 + 1440 | Tap 'Check status' with nothing typed | Message | Nothing happens | **FAIL (AQC-08, A03-09)** |  |
| 47 | Track: wrong reference (local, lookup blocked) | 390 + 1440 | Type MF-REQ-261202-0000 | Clear message | 'Tracking is unavailable right now — message us on WhatsApp…' with a WhatsApp button | **PASS** | `shots/t11-mobile-track-wrong-ref.png` |
| 48 | Track: not found / found / too many lookups (answers faked locally) | 390 + 1440 | Fake each server answer | Right message each time | 'No request found…'; 6-stage timeline with rate; 'Too many lookups…' | **PASS** | `shots/t11-mobile-track-found-mock.png` |
| 49 | Track: link with reference | 390 | Open /track?ref=MF-REQ-261202-1234 | Box filled, lookup runs | Box empty | **Not built (AQC-06)** |  |
| 50 | Account /account | 390 + 1440 | Empty, bad email, sign in, register, forgot | Messages; sign-in | Messages work; sign-in answers 'Preview: sign-in is not connected in this preview' (A03-19) | **FAIL (A03-19)** | `shots/t11-mobile-account-signin-result.png` |
| 51 | Travel assistant /travel-assistant | 390 + 1440 | Look for anything interactive | A tool, or clear links | A text page with two WhatsApp buttons; nothing to test | **PASS** | `shots/t11-mobile-travel-assistant.png` |
| 52 | Contact form | 390 + 1440 | Empty submit; good submit | Messages; confirmation | Empty: no message appears (A03-09). Good: WhatsApp link opens; form shows no confirmation (A15-14) | **FAIL (A03-09)** | `shots/t11-mobile-contact-empty-submit.png` |
| 53 | Hotel, flight, group, transport forms | 390 + 1440 | 6 number formats each | Valid numbers accepted | 03xx formats accepted, summary and WhatsApp link shown; +92 and 92 formats refused (A15-13) | **FAIL (A15-13)** |  |
| 54 | Package filters /umrah-packages | 390 + 1440 | Each price, duration and city chip; search; sort; clear | List changes | Price, duration, search, sort and the empty state with 'clear' work; the three city chips change nothing (A03-15) | **PASS with defect (A03-15)** | `shots/t11-mobile-packages-empty-state.png` |
| 55 | FAQ accordions | 390 + 1440 | Tap and keyboard on /faqs, /, /visas/uae | Open and close | Work by tap and by Enter; rows 44-56 px tall | **PASS** |  |
| 56 | Install panel | 390 + 1440 | Open from menu and footer; close | Opens, closes | Opens with Android and iPhone steps; closes by 'Not now' and Escape | **PASS** | `shots/t01-desktop-install-sheet.png` |
| 57 | Unknown addresses | 390 | /book/does-not-exist, /package/does-not-exist, /apply-visa/italy, /news/anything, /services/nope | Real 'not found' | All return status 404 with the site's own 'Page not found.' page | **PASS** |  |
| 58 | 404 page links | 390 | Open a missing address; request its 10 links | All work | 9 internal links all 200, plus WhatsApp | **PASS** | `shots/t12-mobile-404.png` |
| 59 | Address with ?utm_source= | 390 | Open / and a package page with utm tags | Page loads normally | Loads; on / the source is remembered; on /umrah-packages nothing is stored (A18-05) | **PASS (page) / see A18-05** |  |
| 60 | Trailing slash and /index.html | 390 | /umrah-packages/ and /umrah-packages/index.html | Page loads | Both 200 (see A07-15) | **PASS** |  |
| 61 | JavaScript off | 390 | 13 pages | Content and a way to contact | Content, phone and WhatsApp on all 13; menu button and all forms dead with no message | **PASS with defect (AQC-09)** | `shots/t12-nojs-mobile-_book_umrah-economy-15.png` |
| 62 | Script errors on load | 390 | Open all 168 pages | None | 0 script errors; the only console line is the 404 page reporting its own 404 status | **PASS** |  |

### Console errors explained

`evidence/SWEEP.md` lists one page with a console message: the "page not found" page. The message is the browser noting that the address itself returned status 404, which is correct. My own run of all 168 pages found no script errors. The "failed to load" lines in my logs are my own blocking of Google Tag Manager and are not site errors.

## What I could not check, and how to test it safely

- A real save into the database, and what the staff console shows afterwards: not allowed on the live site and no staging site exists. Test on staging with the list in AQC-07.
- Whether a new booking or visa reference is found by Track (A03-28): the mirroring code exists in this repository but I could not confirm it runs on the live server. Test on staging, or the owner checks one real reference.
- The live Track service itself: the local copy blocks it; I used faked answers. One real lookup with a reference the owner supplies would confirm it.
- Real phones: iPhone and Android file pickers, camera capture, HEIC photos, WhatsApp opening with the prepared message, Android Back button, 'Add to Home screen'. Needs two real handsets on staging.
- Database rules and size limits with real 600 KB files, and behaviour on a real slow or dropping mobile connection (simulated only).
- Tablet width (768 px) and landscape phones: not part of this charter; see the sweep evidence.
- Screen-reader announcement of errors: only keyboard order and focus were checked (see A03-22).

**Safe staging test list** (needs the staging site and test database from A05-11; one Android phone and one iPhone; about 30 minutes):

1. Book Economy Umrah for 2 travellers with three photos taken on the phone and a receipt screenshot. Check: the record, the three documents and the receipt open in the staging console; the reference in the console is the one on the phone.
2. Type that reference into Track. Check: it is found.
3. Repeat step 1 and switch to aeroplane mode just before Submit. Check: what the phone shows after 30 seconds; whether anything arrives when the connection returns.
4. Apply for a UAE visa choosing "Decide with our team", then again with "Bank transfer now" and a receipt.
5. On the iPhone, attach a photo straight from the photo library and one from the Files app. Check: is it accepted, and does it arrive.
6. Tap every WhatsApp button once. Check: WhatsApp opens with the prepared message.
7. Press the phone's Back button on each step and on the result screen.
8. Send the trip planner and the hotel form. Check: one lead each in the staging console.

Never run this list on the live site: every step would write a real booking or lead into the production database.

## Questions for the owner

1. Should tours be bookable online with a receipt, like Umrah packages? Today the booking form lets a visitor switch to any of 7 tours (AQC-04). If not yet, we remove them from that list.
2. What is the largest group you would accept through the online form (for the travellers limit in AQC-05)?
3. Do customers send you iPhone photos (HEIC) or only JPG and PDF? This decides whether the upload should convert them or refuse them with a clear message (AQC-01).
4. Can you supply one real reference number from a recent website booking, so one Track lookup can confirm that new bookings appear there (A03-28, AQC-06)?
5. Will a staging copy of the site and a test database be set up (A05-11)? Without it the real save can only be tested on the live site, which I recommend against.
