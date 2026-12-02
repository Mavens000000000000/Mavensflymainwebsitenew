# Visual design — does MavensFLY look like a premium travel brand? (Specialist 04)

Audit date: 2 December 2026. Nothing on the website was changed. Every visual change below needs your approval of screenshots before it is published.

## The one-minute version

**Verdict: a tidy, honest, consistent site, but not yet a premium travel brand.** It looks like one company made it, which many rivals cannot say. What holds it back is three things, in this order:

1. **Photographs.** Twelve stock pictures carry 168 pages. Four of them open 120 pages. Three are nearly the same picture of the Kaaba. Two banners are stretched to about three times their real size. The one photo of your real office is washed out. In travel, the photos are the product.
2. **The banner at the top of every page.** White text is printed straight onto busy photos. On 68 of 167 pages it fills the whole first phone screen with text. On the home page your main button, "WhatsApp Enquiry", is navy on a navy-tinted photo and nearly invisible.
3. **Discipline.** 20 text sizes, 35 spacing values and 4,667 hand-copied bits of styling. Premium design uses few values, everywhere.

None of this needs a rebuild. The colours, the typefaces, the cards and the phone controls are worth keeping. This report gives exact values and page-by-page layouts to build from.

## What I looked at

- The first screen of all 168 pages on phone and desktop, and on tablet for key pages.
- Full scrolls of the home page, the Umrah packages page and the Economy package page, on phone and desktop.
- The measured design values in `evidence/SWEEP.md`: sizes, colours, corners, shadows, every image on every page.
- The stylesheet `assets/css/site.css`, line by line, and the styling written inside the 168 pages.
- All 12 photographs, opened one by one.
- My own measurements on the local copy only (nothing clicked, nothing sent): how readable the banner text is against the photo on every page, banner heights, footer alignment, button visibility.
- Public research on travel websites (Baymard Institute, read 2 December 2026) for principles. I copied no design.

## What is working — keep it

1. **One brand look on every page.** Navy and blue, Montserrat for headings, Nunito for text. The same header, cards and footer everywhere.
2. **A proper foundation.** The stylesheet already names its colours, three shadow levels and animation timings. We build on it.
3. **It fits every screen.** No sideways scrolling and no jumping layout on any of 168 pages.
4. **Package cards.** Photo, name, days, a large price with "from · per person", one button. The navy VIP card marks the top package well.
5. **Honest captions.** "Representative photo — not a MavensFLY group", photographers credited. Rare in this market. Keep them in any redesign.
6. **Calm movement.** Short, gentle animations that switch off for people who ask their phone to reduce motion.
7. **App-like phone controls.** The bottom bar with the raised Enquire button, and the fixed price bar on package pages.
8. **Buttons.** 48 px tall everywhere, easy to tap.
9. **The enquiry card under the home banner.** "I need / Duration / Departing from" is the right idea in the right place.
10. **The Madinah golden-hour photo** and the **route diagram** on package pages. Both are genuinely good.

## Verdict by page type

**Home page** — `home--desktop-fold.jpg`, `home--mobile-fold.jpg`
- Keep: enquiry card, package cards, the order of sections.
- Change: invisible main button; eight lines of text over the crowd photo on a phone; tours shown as a table; page is 15 phone screens long; third package laid out differently from the first two on desktop.

**Umrah packages page** — `umrah-packages--mobile-fold.jpg`, `umrah-packages--desktop-s02.jpg`
- Keep: the cards and the prices.
- Change: a full phone screen of filters before the first package (it starts 1.6 screens down); Umrah and tours mixed together; tour cards share the same two photos.

**Package page** — `package__umrah-economy-15--mobile-fold.jpg`, `package__umrah-economy-15--desktop-s01.jpg`
- Keep: facts strip, included / not included lists, route diagram, the booking card that follows you on desktop, the fixed price bar on phones.
- Change: one photo for the whole page; day-by-day lines cut off with "…"; the price printed five times.

**City and length pages** (Lahore, 15-day, family…) — `umrah-packages__lahore--mobile-fold.jpg`
- Reads as template: the same Kaaba photo, a first screen that is all paragraph, no product in sight.

**Hajj page** — `hajj-packages--mobile-fold.jpg`
- The weakest first screen on the site: 583 characters of small white text over a crowd, taller than the phone itself (961 px).

**Visa pages** — `visas--desktop-fold.jpg`, `visas__united-kingdom--mobile-fold.jpg`
- Keep: the three-fact box (processing, stay, fee) is clear and useful.
- Change: the visa list is a grid of text-only boxes; white text over bright clouds on the aeroplane-wing banner; the Eiffel Tower opens 29 pages.

**Booking and visa application forms** — `book__umrah-economy-15--mobile-fold.jpg`
- Keep: the three-step progress line is clean and reassuring. This is the most "product-like" design on the site.

**Guides and policy pages** — `guides__ihram-guide--mobile-fold.jpg`, `info__payment-methods--mobile-fold.jpg`
- Keep: numbered sections, comfortable reading width.
- Change: the unreadable blue label over the banner; the office sign cut in half behind the Payment Methods headline. These pages do not need a photo banner at all.

**Tours and tour pages** — `tours--desktop-fold.jpg`
- Reads as template: the Istanbul photo for Baku and for Turkey, a beach resort for Dubai (already reported by a colleague as A08-12).

**Footer, every page**
- Change: on phones the text touches the left edge of the screen.

## What is wrong (verified)

Each item has its evidence in the data file. Numbers were measured on 2 December 2026.

**A04-01 · High · Main home-page button nearly invisible.**
"WhatsApp Enquiry" is navy on a navy-tinted photo. Measured difference between button and background: 1.17 to 1 on a phone, 1.10 to 1 on desktop. A button needs at least 3 to 1 to be seen as a button. "See Ramadan packages" has the same fault (1.4 to 1.8). Fix: a white button with navy text on dark backgrounds. Small job.

**A04-03 · High · Banner text printed over busy photos.**
On phones, the intro paragraph is partly below readable contrast on 27 pages, the fact pills on 49, the breadcrumb on 23. On desktop the headline itself is partly below the minimum on 27 pages (the aeroplane-wing photo with bright clouds). Fix: put the text on a solid navy panel, and show the photo clean.

**A04-04 · High · A whole first screen of text.**
On 68 of 167 pages the banner fills all the space on a phone's first screen. Three are taller than the phone. On 31 of 43 key pages there is nothing to tap in the first screen except the menu and the bottom bar. On desktop, banner text runs to 144 characters per line (comfortable is 45–75). Fix: one headline, one sentence, one button; move the rest of the words just below, unchanged.

**A04-06 · High · Twelve stock photos for 168 pages.**
98 pages show a single photo. Four photos open 120 pages. The hotel banner is a 422-pixel-wide picture stretched to 1,440. No picture shows a room, a meal, a coach, a guide or one of your groups. Fix: a library of about 40 images, yours first, to a written brief.

**A04-07 · Medium · The office photo.**
Your only real photo is bleached by the lights, and on five pages it is used as a dark banner where the sign reads "Global Trav / Visas & Um". Fix: six planned photos of the office and team; plain navy headers on policy and sign-in pages.

**A04-02 · Medium · Unreadable blue label on 40 pages.**
The small label above the headline on guides, service and policy pages is dark blue on a dark photo: 1.6 to 1. One line in the stylesheet fixes it.

**A04-05 · Medium · Footer touches the screen edge.**
On all 168 pages the footer columns start at the very edge of a phone screen; the rest of the page has a 24 px margin. One line fixes it.

**A04-08 · Medium · Text sizes are not on a scale.**
20 sizes on a phone, 11 of them between 12 and 17 px. The home headline (42 px) is smaller than every inner-page headline (56 px) and only 2 px bigger than the section headings under it. The "Check options" button is in Arial, not the brand typeface.

**A04-09 · Medium · Styling copied into the pages.**
4,667 hand-written style snippets in 191 variations. One "pill" is written out 100 times. This is why any approved design change is slow and risky to roll out. It must be tidied first, with no visible change.

**A04-10 · Medium · Tours as a table on the home page.**
On a phone the price column is off the screen. Tours are the only product on the home page with no photo.

**A04-11 · Medium · Umrah page: filters before products.**
On a phone, 693 px of search and filter controls for ten items; the first package starts 1,389 px down.

**A04-12 · Medium · Package page.**
One photo. Day-by-day lines such as "Makkah — prayers at the Haram, guided …" are cut after six words. "PKR 285,000" appears five times on a phone.

## What I recommend

### Quick wins (hours, not days) — still need your OK on screenshots
1. White button on dark backgrounds (A04-01).
2. Light-blue label on inner-page banners (A04-02).
3. Footer margin (A04-05).
4. Buttons all in the brand typeface (part of A04-08).
5. Limit banner paragraphs to a readable width on desktop (part of A04-04).

### The visual direction — exact values (A04-14)

**Typefaces.** Keep both. Montserrat for headings, Nunito for everything else.

**Sizes** (size / line height, phone → desktop):
- Home headline: 34/40 → 56/60, extra-bold
- Page headline: 30/36 → 44/50, extra-bold
- Section heading: 24/30 → 32/40, bold
- Card title: 18/26 → 20/28, bold
- Intro sentence: 17/28 → 18/30, at most 60 characters a line
- Body text: 16/26
- Small text: 14/22
- Label: 12/16, bold capitals, spacing 0.08em
- Price: 28/32, extra-bold
- Three weights only: 500, 700, 800. (Today: 20 sizes, 5 weights.)

**Colours and their jobs** (brand colours unchanged):
- Navy `#102748` — headings, main buttons
- Deep navy `#05101F` — footer, dark bands
- Blue `#0063BE` — links and labels on light backgrounds
- Light blue `#7FBFF6` — labels on dark backgrounds
- Body text `#2E425C`, secondary text `#3F5875`
- Page `#F2F6FC`, cards `#FFFFFF`, soft band `#E2EAF6`, lines `#C9D7E9`
- WhatsApp green — only on WhatsApp buttons (A04-13)
- Text on photos: always on a navy panel or a dark tint, never on the bare picture

**Spacing.** Only these steps: 4, 8, 12, 16, 24, 32, 48, 64, 96 px. Page margin 20 px on phones, 24 px above. Sections 48 px apart on phones, 96 px on desktop. (Today: 35 different values.)

**Corners.** Three: 12 px for buttons and fields, 24 px for cards and photos, fully round for pills. (Today: 11.)

**Shadows.** Keep the three you have: resting card, raised, pop-up sheet. One shadow per element.

**Buttons.** 48 px tall (52 px in the banner). Main: navy with white text. On dark: white with navy text. WhatsApp: green with the WhatsApp mark. Second choice: navy outline. One main button per screen.

**Cards.** Photo on top (4:3 on phones, 3:2 on desktop), package level on the photo, title, one line of three facts with icons, price, one full-width button. The whole card can be tapped.

**Photographs.** Wide originals, at least 2,400 px. Separate crop for phones so the subject stays in view. No words on the detailed part of a picture. Captions and credits stay.

**Icons.** One outline set, 24 px, 1.75 px line, the same weight as the bottom-bar icons you already have. No emoji. One drawn arrow.

**Movement.** Keep today's timings (0.1, 0.2, 0.3 seconds). Cards lift 2 px under a mouse. Sheets slide up. No sliding carousels on their own, no scroll tricks.

### WhatsApp buttons that look like WhatsApp (A04-13)
Your sales happen on WhatsApp, yet no button carries the green or the mark. Two options to show you: bright green `#25D366` with navy text, or deep green `#1A7A4C` with white text. (White on today's unused green would be too faint: 2.9 to 1.)

### Show proof, do not just state it (A04-18)
One "proof strip" used under the home banner, beside package prices and on the contact page: registration number with the certificate, the office photo, the founder's name and face, a Google rating linked to Google once reviews exist. Only what you can prove. No invented badges.

### A touch of warmth — your decision (A04-19)
Everything is navy or blue: calm and trustworthy, but cool, closer to a bank than a pilgrimage. Option A: add no colour, let better photos bring the warmth. Option B: one warm accent in three places only — a sand background `#FBF7EF` for Umrah sections, soft gold `#D9B45B` for the VIP and Ramadan labels. We show both; you choose.

### Home page layout (A04-15)

**Phone**
1. Top bar and header as now, plus a WhatsApp icon beside the menu.
2. Banner, at most 560 px: clean photo (240 px), then a navy panel with label, headline (up to 3 lines), one sentence, green WhatsApp button, white "See Umrah packages" button.
3. Enquiry card, as now, peeking into the first screen.
4. Proof strip, 2 × 2.
5. Three Umrah cards in a swipe row, next card peeking.
6. Ramadan band (in season).
7. Tours as photo cards in a swipe row.
8. Other services, 2 × 2 small tiles.
9. Three steps in one card.
10. Visit us: new office photo, address, map link, hours.
11. Four questions.
12. Footer.
Target: about 9 screens instead of 15.

**Desktop**
1. Header with Tours and Hajj added to the menu.
2. Banner 600 px: text on the left half, photo on the right half fading toward the text, enquiry bar overlapping the bottom as now.
3. Proof strip, four across.
4. Three equal Umrah cards in one row, so they can be compared line by line.
5. Ramadan band.
6. Four tour cards.
7. Four service tiles.
8. Three steps side by side.
9. Office: photo left, details right.
10. Questions left, contact card right.
11. Footer.

### Umrah packages page layout (A04-16)

**Phone**
1. Short banner, at most 300 px.
2. One slim row that stays in view: "Umrah / Tours / All" and a "Filter" button.
3. Package cards straight away — the first one starts in the first screen.
4. "Compare the three packages" table: nights in each city, hotel class and distance, room sharing, transport, price. Swipe between columns.
5. What every package includes, with icons.
6. Other lengths (5, 7, 14, 21 days, family) as chips.
7. Tours teaser: three photo cards and a link — not mixed into the Umrah list.
8. Questions, visible.
9. Departure cities as chips.
10. Contact band and footer.

**Desktop**
Banner 320 px; filters in one row under it; three Umrah cards in the first screen; comparison table full width; the rest in two to four columns.

### Package page layout (A04-17)

**Phone**
1. Photo gallery, 4 to 6 pictures, swipe by hand, "1/5" counter. No text on the photos.
2. Title, one line, and a row of facts with icons.
3. Price block: "From PKR 285,000 per person · quad sharing", one "Book this package" button, one WhatsApp button.
4. At a glance, six icons: visa, flights, hotels, transport, Ziyarat, meals — each marked included or not.
5. Where you stay: one card per city, with hotel class, distance from the Haram and a photo (needs your hotel list).
6. Day by day as a timeline, full sentences, nothing cut off.
7. Included / Not included, as now.
8. Prices by room type (needs your prices).
9. Route diagram, as now.
10. How payment works, and the office.
11. The other two packages.
12. Questions.
The fixed price bar stays, and appears only after the price block has scrolled away. The second price box near the bottom goes.

**Desktop**
Gallery as one large photo with four small ones, 480 px tall. Below: content in the left two-thirds, the booking card in the right third following you down the page (keep the one you have). The facts strip stays but without a second pair of buttons.

### How to roll this out safely
1. Quick wins first, each with a before-and-after screenshot for you.
2. Tidy the copied styling into named parts (A04-09) — proof is that the screenshots do not change.
3. Mock up three pages (home, Umrah packages, one package) at phone and desktop size. You approve or change them.
4. Only then build, one page type at a time, with screenshots each time.

## Opportunities

- **Your own photographs** are the cheapest premium upgrade there is: six office and team photos now, group photos (with consent) from the next departure.
- **A comparison table** for the three Umrah packages: visitors choose on one screen.
- **A gallery on package pages**: public research found travellers rely on photos and maps to judge a trip and drop trips that do not say what is included.
- **Seasonal dressing**: the Ramadan band shows the idea; with a warm accent it can mark each season without redesigning.

## What I could not check, and what you would need to provide

- **Real phones in daylight.** I used an emulated phone screen. A quick look on two or three real handsets would confirm the contrast findings.
- **The opened menu, the Enquire sheet and the "Get the app" sheet.** Not opened in this pass.
- **Your photo archive, the licences for today's stock photos, and any brand guideline.** Not available to me.
- **A vector logo.** I saw only two PNG files.
- **Which hotels you use.** Needed before hotel photos and names can appear.
- **Whether the changes raise enquiries.** No visitor statistics are connected yet (see specialist 18), so I cannot say how many people leave at the first screen. That is "not measured".

## Questions for you

1. Do you have your own photos — office, staff, groups, the hotels you use? Can you take the six office photos listed under A04-07?
2. Are the brand colours strictly navy and blue, or may we show one mock-up with a warm accent?
3. WhatsApp buttons: bright green with dark text, or deep green with white text?
4. Do you have the logo as a vector file, and any brand guidelines?
5. Which Makkah and Madinah hotels go with each package, and may we name and show them?
6. Is there a budget for about 40 licensed photographs, or free-licence and your own only?
7. Shall we mock up the home page, the Umrah packages page and one package page first?

## Sources for the general principles (read 2 December 2026)

- Baymard Institute, "Travel Site UX Best Practices": https://baymard.com/blog/travel-site-ux-best-practices
- Baymard Institute, "Tours and Experiences" research launch article: https://baymard.com/blog/tours-and-experiences-launch
- Search queries used: "travel package detail page design best practices photo gallery itinerary price sticky booking UX research"; "Baymard travel accommodation site UX research image gallery trust findings".

Scripts, measurements and contact sheets are in my scratch folder: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/04`.
