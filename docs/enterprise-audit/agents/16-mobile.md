# Agent 16 — How the site works on phones and tablets

Audit date: 2 December 2026. I changed nothing. I never tapped or submitted anything on the live site. Every tap, menu and form test was run on the private local copy, which the evidence pack shows is the same files as the live site.

One limit to keep in mind while reading: everything here was measured in a desktop browser pretending to be a phone. No real Android phone or iPhone was available. Where that matters I say so, and point 16 is a 15-minute check you can do on your own phone.

## The five things that matter most

1. **After "Enquire → Check options", the WhatsApp button opens below the screen (A16-01, High).** The round Enquire button is on every phone page. Pick three options, tap "Check options", and a box says "Your enquiry is ready… Tap below". The button it means is under the edge of the screen unless the visible height is about 780 px or more. At 640, 672, 700 and 720 px high, none of the button shows. A "360×800" phone, the most common screen in Pakistan, never gives the browser all 800 px. On a small phone (320×568) nothing seems to happen at all. The fix is two lines.
2. **The booking form still becomes wider than the phone from step 2.** My colleague has documented this (A03-13) and I confirm it at more sizes: 66 px too wide at 320, 26 px at 360, 19 px at 375, 4 px at 390, fine from 412. The visa form does it only at 320. Together with the 600 KB upload limit (A03-08) this remains the biggest mobile blocker on the site. I did not list it again.
3. **Hold the phone sideways and the site struggles (A16-02, A16-03).** The open menu cannot be scrolled, so Contact, "Install the app" and "WhatsApp Enquiry" can never be reached. The header and bottom bar together cover 39–48% of the screen.
4. **Every text box is 15 px, the size at which iPhones zoom in (A16-04).** All 48 fields on the site. About one phone visitor in ten in Pakistan uses an iPhone (StatCounter, November 2026). One line of CSS fixes it.
5. **More than half of everything tappable is smaller than a fingertip (A16-06).** The big buttons are fine. The phone number at the top of every page, the 12 footer links and the WhatsApp links written inside sentences are not.

The good news comes first in the detail below: as pages load, the phone layout is sound.

## What I looked at

- The evidence pack's phone sweep of all 168 pages at 390 px (overflow, tap sizes, small text, fixed bars, page length, layout shift).
- Every page again, on the local copy, at 13 screen sizes: four upright phones (320, 360, 412, 430 px wide), six sideways phones (568×320 up to 932×430) and three tablets (768, 820, 1024 px). That is 2,184 page loads.
- The menu, the Enquire panel and the "Get the app" panel, opened at 12 sizes; the Enquire panel again at nine realistic screen heights.
- The booking form and a visa form, stepped through to the payment step at seven widths. Nothing was submitted.
- The stylesheet (`assets/css/site.css`) for breakpoints, text scaling, notch handling and hover rules; the menu and panel script.
- Every form field: keyboard type, autofill hints, text size.
- The "Install the app" promise: `manifest.json`, icons, the panel wording, and whether anything works offline.
- Tablet layout at 768 px on seven page types.
- About 45 screenshots, from my own 160 and the shared set.
- StatCounter's public Pakistan pages for phone systems and screen sizes, read 2 Dec 2026.

My scripts, results and screenshots are in
`/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16`
(screenshots in the `shots` folder inside it).

## What is working — keep it

- **No page scrolls sideways when it loads.** 168 pages × 13 screen sizes: zero.
- **The main controls are finger-sized.** Menu button 48×48, bottom-bar items 56 px high, Enquire button 60 px, every button and field at least 48 px, Copy buttons 72×44.
- **Text is large.** Body text 16.5 px, headings 34–36 px on phones.
- **Nothing jumps while loading.** Layout shift is 0 on all 168 pages.
- **The right keyboards open.** Phone boxes bring up the number pad, email boxes the email keyboard, dates the phone's own date picker.
- **The bottom bar keeps clear of the iPhone home line.**
- **The page behind an open panel does not scroll**, and the menu works at every upright phone size.
- **Nothing depends on hovering. Pinch-zoom is not blocked. Reduced-motion settings are respected.**
- **Tablets get a real two-column layout**, and the full menu appears from 901 px.
- **The app manifest is valid** and its icons are the right sizes.

## How much of the screen the fixed bars take

Header 77 px + bottom bar 69 px = 146 px on every page.

| Screen | Covered |
|---|---|
| 430×932 | 16% |
| 360×800 | 18% |
| 320×568 | 26% |
| 667×375 sideways | 39% |
| 800×360 sideways | 41% |
| 568×320 sideways | 46–48% |
| 768×1024 tablet | 14% |

Upright this is acceptable. Package pages add a price bar on top (A03-14).

## How long the pages are on a phone

At 360×800 the middle page is 6.1 screens long. The longest are Guides (16.2 screens), Home (16), Destinations (15.2), FAQs (14.7) and Visas (12.4). At 320×568 the home page is 23.4 screens. Colleagues cover where the enquiry button sits on those pages (A15-06).

## What is wrong — verified

Each item gives the page, the width and a screenshot in my `shots` folder.

### A16-01 · High · Enquire panel: the WhatsApp button opens below the screen
- **Where:** every page, bottom-bar Enquire button. Visible heights of 720 px or less; partly hidden at 760.
- **Measured:** button at y = 714–772 on screens 640–720 px high: 0 px visible. At 320×568 no part of the result shows and even "Close" is off-screen.
- **Screenshots:** `enquiry-sheet-result-360x700.png`, `enquiry-sheet-result-360x640.png`, `enquiry-sheet-result-320x568.png`.
- **Fix (no visible change):** scroll the result into view and move focus to the button. Better: one step, "Send on WhatsApp →" (as A03-10 and A15-05 propose).

### A16-02 · Medium · Sideways phone: menu links cannot be reached
- **Where:** every page, 568×320 to 844×390.
- **Measured:** 2 to 4 of 7 links unreachable (always "Install the app" and "WhatsApp Enquiry"; "Contact" and "FAQ" on shorter screens). Scrolling to 3,000 px changes nothing.
- **Screenshot:** `menu-open-667x375-scrolled.png`.
- **Fix (no visible change upright):** let the open menu scroll inside the screen height.

### A16-03 · Medium · Sideways phone: bars cover 39–48% of the screen
- **Where:** every page below 900 px wide when held sideways.
- **Measured:** headline not on the first screen on 168 of 168 pages at 568×320, 66 at 667×375, 58 at 800×360.
- **Screenshots:** `home-landscape-667-scrolled.png`, `enquiry-sheet-667x375.png`.
- **Fix (visible, sideways only):** on short screens let the header scroll away and slim the bottom bar.

### A16-04 · Medium · All form fields are 15 px: iPhones zoom in
- **Where:** the Enquire panel on 168 pages and forms on 33 pages.
- **Measured:** 48 of 48 fields at 15 px. The zoom itself is standard iPhone behaviour; not seen here because no iPhone was available.
- **Fix (1 px larger text in boxes):** 16 px on phones.

### A16-05 · Medium · 15 destination pages: "Nearby destinations" in two squeezed columns
- **Where:** `/destinations/istanbul`, `baku`, `makkah`, `madinah`, `jeddah`, `taif`, `paris`, `london`, `switzerland`, `maldives`, `abu-dhabi`, `bangkok`, `langkawi`, `kuala-lumpur`, `singapore`.
- **Measured at 360 px:** 98 px of text width per card; "Cappadocia", "Switzerland", "Makkah Al-Mukarramah", "Madinah Al-Munawwarah" are wider than their box on 7 pages. Still two columns at 412 px.
- **Screenshots:** `dest-istanbul-360-related.png`, `dest-istanbul-320-related.png`.
- **Fix (visible):** one column on phones, like every other card list.

### A16-06 · Medium · Small tap targets — see the table below

### A16-07 · Medium · "Get the MavensFLY app" is a home-screen shortcut
- **What a visitor gets, exactly:** a panel with written steps ("Browser menu → Add to Home screen"). If they follow them: an icon that opens the same website without the address bar. No install button. Nothing stored for use without a connection (no service worker: `/sw.js` and `/service-worker.js` return 404 on the live site). No notifications. The panel says it "opens straight into the finder"; there is no finder — it opens the home page.
- **Screenshot:** `install-sheet-360x800.png`.
- **Fix (wording, your approval):** call it "Add MavensFLY to your home screen", or build the real thing (A16-15).

### A16-08 · Medium · Price tables run off the side with no hint that they slide
- **Where at 360 px:** `/flights` (232 px hidden: the return fare entirely, the one-way fare cut in half), `/hotels` (two tables, price column cut), `/transport`, `/umrah-cost-from-pakistan`. At 320 px, 14 more pages. The home page table is A03-21.
- **Screenshots:** `hotels-360-table.png`, `flights-360-table.png`.
- **Fix (visible):** tighter three-column tables that fit; rows as small cards for the four-column Flights table.

### A16-09 · Low · Small text — see the table below

### A16-10 · Low · About 310 buttons use the phone's default font
- **Where:** "Check options →" on all 168 pages; Continue, Back, Submit in the booking and visa forms.
- **Measured:** buttons report "Arial" (the browser default), links and text report "Nunito".
- **Fix (visible, tiny):** one line, `font-family: inherit`.

### A16-11 · Low · 320 px phones: one headline cut off, long headlines on 4–5 lines
- **Where:** `/news` ("News & Announcements." is clipped); 25 inner pages wrap to four or five lines.
- **Screenshot:** `news-320-fold.png`.
- **Fix (visible at 320–400 px):** smaller headline floor and allow long words to wrap.

## Tap targets by component (360 px phone, all 168 pages)

5,141 tappable items. 2,760 are under 44 px. 295 are under 24 px.

| Component | Size | How many |
|---|---|---|
| Footer links | 37 px tall | 2,016 (12 a page) |
| Phone number, top bar | 100×29 px | 168 |
| Links inside sentences ("Plan my trip on WhatsApp →") | 18–21 px tall | 157 on 62 pages |
| "Need a different length? 5 days · 7 days…" | 42×35 px | 137 on 39 pages |
| Small-print links ("Egypt visa for Pakistanis") | 18 px tall | 50 on 42 pages |
| Phone numbers in contact rows | 19 px tall | 27 on 15 pages |
| "See Bahawalpur Umrah package" style links | 18 px tall | 24 on 12 pages |
| "Apply on WhatsApp →" text links | 19 px tall | 21 on 8 pages |
| Tour names in tables | 20 px tall | 13 on 10 pages |

Passing: menu button, bottom bar, Enquire button, all buttons, all form fields, Copy buttons, filter chips.

Of the 295 under 24 px, 242 are links inside a line of text (the accessibility rule exempts those) and 53 stand alone and fail it.

## Small text by component (360 px phone)

| Component | Size | Where |
|---|---|---|
| "Enquire" on the round button | 10 px | 168 pages |
| Bottom-bar labels | 11 px | 168 pages |
| "Government Registered" | 11 px capitals | 168 pages |
| Photo credit on the page photo | 11 px | 96 pages |
| Phone number, top bar | 12 px | 168 pages |
| Footer photo credits (about 239 characters) | 12 px | 168 pages |
| Step labels in booking and visa forms | 12 px | 23 pages |
| "Representative photo" captions | 12 px | 24 pages |
| Breadcrumb line | 12.5 px | 167 pages |

Body text (16.5 px) and headings are fine.

## What I recommend

### Fixes with no visible change (can go ahead)

| Issue | Change | Effort |
|---|---|---|
| A16-01 | Scroll the Enquire result into view; keep Close reachable | Under 2 hours |
| A16-02 | Let the open menu scroll on short screens | Under 2 hours |
| A16-13 | Autofill and keyboard hints on all form fields | Under 2 hours |

A16-13 in a sentence: only 4 of 29 phone-number boxes offer the visitor's saved number; copy the booking form's pattern to the other 25.

### Visible changes (need your approval, with before and after screenshots)

| Issue | Change | Effort |
|---|---|---|
| A16-04 | Form text 15 → 16 px on phones | Under 2 hours |
| A16-05 | Destination cards one column on phones | Under 2 hours |
| A16-03 | Slimmer bars when the phone is sideways | Under 2 hours |
| A16-06 | Bigger footer links, phone number and in-text WhatsApp links | Half a day |
| A16-08 | Price tables that fit a phone | Half a day |
| A16-09 | Bottom-bar labels and trust line to 12 px, phone number to 14 px | Under 2 hours |
| A16-10 | Buttons in the site font | Under 2 hours |
| A16-11 | Headline size on the narrowest phones | Under 2 hours |
| A16-12 | Keep clear of the iPhone notch and status bar | Under 2 hours |
| A16-14 | Tablet polish: shorter text lines in guides, smaller photo on the booking form | Under 2 hours |

### Wording (your approval)

- A16-07: rename "Get the MavensFLY app" to "Add MavensFLY to your home screen" and remove the word "finder".

### Two recommendations I could not confirm on a device

- **A16-12 · iPhone notch.** The page asks to draw edge to edge. Only the bottom bar keeps clear of the hardware. In emulation the top-bar phone number sits inside the status-bar zone when opened from the home-screen icon, and text starts inside the notch zone when sideways. Not checked on a real iPhone.
- **A16-14 · Tablet.** The 768 px layout is designed, not stretched. It keeps the phone menu and bottom bar up to 900 px, and guide text runs about 85 characters a line. Polish only.

## Opportunities

- **A16-15 · Make the home-screen version worth installing.** A small offline page with the office WhatsApp number, phone number, address and the customer's booking reference — useful in Makkah with no data. A real Install button on Android. A square icon that reads at 48 px. Two long-press shortcuts: "Track my booking" and "WhatsApp us". About a day. Prices should not be stored offline: stale prices are worse than none.

## What I could not check, and what you would need to provide

- **Real phones.** The on-screen keyboard over the forms, the camera option on uploads, the iPhone zoom, and the real home-screen install. See A16-16 below.
- **The browser's real visible height on customers' phones.** I tested at assumed heights from 640 to 800 px.
- **Which phones your visitors use.** No analytics is connected. National figures (StatCounter, November 2026): Android 90.38%, iPhone 9.58%; most common screen 360×800 (19.84%).
- **Loading speed and data use on mobile networks** — left to the performance specialist.
- **Colour contrast and screen readers** — left to the accessibility specialist.

### A16-16 · A 15-minute check on your own phone (do not press any final Submit button)

1. Android, `/book/umrah-economy-15`: tap the WhatsApp-number box. Is the box still visible above the keyboard? Can you reach "Continue" without closing the keyboard?
2. Same form, step 2: tap "Choose file". Is "Camera" offered? Is a normal camera photo accepted?
3. Any iPhone, `/contact`: tap the phone box. Does the page zoom in?
4. iPhone and Android: follow "Get the app" and open the icon. Is the top of the page clear of the clock and battery? What appears in aeroplane mode?

Four screenshots would settle all four.

## Questions for the owner

1. Do you want the site to keep saying "Get the MavensFLY app"? If yes, is a day's work to make it useful without a connection acceptable (A16-15)? If not, may we rename it and take it out of the menu (A16-07)?
2. Can you or a staff member do the 15-minute phone check above on one Android phone and one iPhone?
3. Do you see many iPhones among the people who message you? It decides how urgent A16-04 and A16-12 are.
4. Do customers ever say they could not find the WhatsApp button after pressing Enquire?
5. May the footer links, the phone number at the top and the bottom-bar labels be made slightly larger? You will see before and after screenshots first.
