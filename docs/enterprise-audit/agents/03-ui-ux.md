# MavensFLY website — how easy is it to use? (Agent 03, UI/UX)

Audit date: 2 December 2026. Site audited: `mavensflytravel.com` (public website).
Data file with the same findings: `docs/enterprise-audit/agents/03-ui-ux.json` (30 findings, checker result: OK).

The question I was asked: **can a first-time visitor on a phone find the right offer, understand it, and act, without confusion?**

Short answer: they can find and understand the three Umrah packages, and WhatsApp is always one tap away. But when they try to **act through the website's own forms**, several things go wrong, and one of them loses customers today.

---

## In one minute

1. **The Umrah visa form throws applications away.** The form on the "Umrah visa" page (linked from every footer) tells the customer "Your application is with our team" and gives a reference number. It saves nothing and sends nothing. (A03-01, Critical)
2. **Booking and visa forms say "received" before anything is saved.** The reference number then changes. If the save fails, the customer is not clearly told. (A03-02)
3. **Developer notes are printed on customer pages.** "Live URL: /…" appears on 166 pages. The refund policy opens by saying it is "placeholder wording". (A03-03)
4. **More than half the site cannot be reached from the home page.** The menus link to 7 pages out of 167. Hajj, flights, hotels, your policies, 19 visa price pages and 19 visa application forms are invisible to someone browsing. (A03-04, A03-05)
5. **Several forms mislead or block:** the Visas page lists every country twice; "Enquire" and "Request a quote" open a form that demands a payment receipt; normal phone photos are rejected as too large; the contact form shows no error messages; the home page form shows its result where the visitor cannot see it. (A03-06 to A03-10)

What is good, and should be kept: the calm, consistent design; open prices; big buttons; readable text; ready-written WhatsApp messages; the always-visible "Enquire" button on phones.

---

## 1. What I looked at

- **Every page's menus** (header, phone menu, bottom bar, footer) on all 168 pages, and how many taps each page is from the home page.
- **Every page type**, on a phone (390 px wide, and 360, 375, 412 and 320 px where it mattered) and on a desktop (1440 px): home, Umrah packages, length pages, city pages, package page, booking form, visa list, visa country page, visa application form, tours, destination, guide, city agency page, contact, FAQ, track, trip planner, account, travel assistant, policies, "page not found".
- **Real use in a real browser**, on the private local copy of the site (never on the live site): opened the menu and the enquiry panel, filled every form with good and bad input, used the keyboard only, used the Back button, and followed the three main journeys from the home page to "sent". The outputs of 16 logged test runs and about 130 screenshots are kept (paths at the end).
- **What the live forms do when saving**, reproduced safely with the site's own built-in test switch, so nothing was written to your database.
- **Accessibility** (use by people with weak sight or who cannot use a touch screen easily): the automated results already measured for all pages, plus my own keyboard tests, label check on 774 form fields, and contrast measurements of real text.
- **Four read-only checks of the live site** to confirm the live files are identical to the copy I tested (they are).

---

## 2. What is working — keep it

- **One clear headline on every page, visible straight away.** No page slides sideways or jumps about while loading (measured on all 168 pages).
- **Readable text.** I measured 189 text-and-background colour pairs across nine page types. Every one passes the contrast standard (lowest 4.91 to 1; the standard asks 4.5 to 1).
- **Big buttons.** Main buttons are at least 48 px tall; bottom-bar buttons are 75 × 56 px.
- **Honest, visible prices.** "From · per person" on every package. Photos that are not yours are labelled "Representative photo".
- **WhatsApp buttons that arrive with a message already written.** 249 of them inside page content name the package, visa or city.
- **The "Enquire" button in the bottom bar** is on every phone screen, and its panel works well: three choices, result visible, easy to close.
- **The Track page copes with everything**: "Checking…", "No request found", "Tracking is unavailable right now", "Too many lookups" — each in plain words, each with a WhatsApp button.
- **The visa application form's payment step is the right idea**: "Decide with our team (recommended)" is the default, so nobody must pay before a price is confirmed.
- **Bank details with a Copy button on every line**, and a clear warning about fake accounts.
- **Every form field has a label**, and the right keyboard appears (numbers for phone, and so on).
- **A visible outline for keyboard users**, and animations switch off for people who ask their phone for less motion.
- **A helpful "Page not found" page** with ten ways onward.
- **The trip planner** (`/plan`): five small steps, large choices, accepts overseas numbers.
- **The desktop layout** is clean, with the price box staying in view on package pages.

---

## 3. What is wrong (verified)

Each item says what happens, why it matters, the fix, and the proof. "Approval" says whether you need to look at it first.
Sizes: S = under 2 hours, M = up to a day, L = 2–5 days.

### Critical

**A03-01 · The Umrah visa form saves and sends nothing, yet says "Your application is with our team"**
- Where: `/visas/saudi-arabia-umrah` — the page behind "Umrah Visas" in every footer.
- What happens: I filled the three steps (WhatsApp number, passport file, bank receipt) and pressed Submit. The page showed a reference number and "Your application is with our team." The browser sent nothing at all: 0 requests, nothing saved, and no WhatsApp button on the final screen. The reference is a random number.
- Why it matters: a customer may have transferred PKR 32,000–55,000 and will wait for a reply that cannot come. This is the only visa application form reachable from the menus.
- Fix (S): either replace this form with a button to the working form at `/apply-visa/saudi-arabia-umrah` plus "Apply on WhatsApp", or connect it to the same saving code. Then ask staff if anyone has said "I applied on the website and heard nothing".
- Approval: your decision between the two options.
- Proof: screenshot `proof-01-…`; test log `t06_visa.log`; the live page and script are byte-for-byte the same as the tested copy.

### High

**A03-02 · "Booking received!" appears before anything is saved**
- Where: the three `/book/` pages and all 19 `/apply-visa/` pages.
- What happens: the success screen and a reference appear the instant Submit is pressed. The real save happens afterwards. In my test the screen showed one reference for 3.5 seconds, then changed to another; only the second was saved. Until then "Copy reference", "Chat with us now" and "Download Booking PDF" all carried the first, non-existent number. When I made the save fail, the booking page jumped to its top with the only error message 3,207 px further down; the visa form simply kept saying "Application received!" with one small grey line, "Could not submit — please try WhatsApp." The downloaded PDF ends "Preview copy - not a live booking."
- Why it matters: someone who has just paid is told the booking is received when it may not be, and may hold a reference your staff cannot find.
- Fix (M): show "Sending your booking… please keep this page open", and show success only when the save has finished. On failure, stay put, show a red message beside the button, and offer "Send it on WhatsApp instead". Remove the "Preview copy" line from the PDF.
- Approval: look at the new "Sending…" and error screens first.
- Proof: `proof-02a-…`, `proof-02b-…`, `proof-02c-…`; logs `t04_submit.log`, `t05_submit2.log`.

**A03-03 · Developer notes are shown to customers**
- "Live URL: /…" in the header of 166 of 168 pages.
- All four policy pages open with: "…The source file marks it as placeholder wording for the owner to review with counsel…".
- `/guides`: "placeholder editorial content, admin-editable later".
- 14 visa pages: "(live SEO copy)" inside the fee paragraph.
- The trip planner ends: "Preview: … nothing is saved in this preview" (untrue on the live site).
- Why it matters: a family about to send a large transfer reads your refund policy to decide whether to trust you, and is told it is a placeholder.
- Fix (S): delete all of these. Separately, read and approve the four policy texts so that what is published is your real policy.
- Approval: content.
- Proof: `proof-03a-…`, `proof-03b-…`, `proof-26-…`.

**A03-04 · The menus link to 7 pages; 88 of 167 pages cannot be reached by tapping from the home page**
- Every menu repeats the same five items: Umrah Packages, Visas, Track, FAQ, Contact. "Track" has five places. Tours, Hajj, Flights, Hotels, About and the policies have none.
- Unreachable by browsing: Hajj, Flights, Hotels, Transport, Group tickets, About, Plan my trip, Reviews, News, the 4 policy pages, 19 visa country pages, 19 visa application forms, 24 city pages, 9 "services" pages and 4 others.
- Breadcrumbs ("Home / Umrah packages / …") on 167 pages are plain text, not links.
- The 12 city pages mention tours, flights and hotels but link to none of them.
- Why it matters: a visitor who wants a hotel, a flight or your refund policy will conclude you do not offer it.
- Fix (M): the navigation model in section 5.
- Approval: visual.
- Proof: `proof-04-…`; my crawl of all pages (`crawl.json`, `reach.json`).

**A03-05 · The Visas page hides your visa prices and your application forms**
- Each country card says "requirements, fees and processing time confirmed on enquiry" and offers only "Enquire on WhatsApp".
- Yet `/visas/uae` (and 18 like it) has a full fee table, and `/apply-visa/uae` (and 18 like it) is a working three-step form. Nothing links to either.
- Why it matters: visit visas are bought on price. The competitor who shows the fee gets the click. Your staff also answer the same "how much, which documents" questions by hand.
- Fix (M): card → "Fees & requirements" → country page → "Apply online — 3 steps" (plus WhatsApp).
- Approval: visual, and your decision on whether you want online visa applications.
- Proof: `proof-05-…`; log `t06_visa.log`.

**A03-06 · The Visas page lists every country twice; the FAQ lists every guide twice**
- `/visas` shows 40 cards: the 20 entries, then the same 20 again. It is 11.7 phone screens long.
- `/faqs` shows 52 guide rows for 26 guides, each with a technical address such as `/guides/ihram-guide` printed under the title.
- Fix (S): remove the second copy and the address line.
- Proof: `proof-06a-…`, `proof-06b-…`.

**A03-07 · "Enquire" and "Request a quote — free, no obligation" open a form that demands a payment receipt**
- On an Umrah package page, four buttons lead to the same booking form: "Book this package" (twice), "Request a quote" and, on phones, "Enquire".
- That form asks for photograph, passport and CNIC, then offers only "Bank transfer" (receipt required) or "Cash at our Lahore office". It shows "Total payable PKR 570,000" for two people, worked out from the "from" price.
- Elsewhere the site promises the opposite: "no payment at this stage", "Prices are confirmed in writing before you pay anything."
- Fix (M): add a default third choice, as the visa form already has: "Reserve now — we confirm your price first (recommended)". Rename "Total payable" to "Estimated total". Make "Enquire" and "Request a quote" open a short enquiry; keep "Book" for the full form.
- Approval: your decision.
- Proof: `proof-07a-…`, `proof-07b-…`, `proof-07c-…`.

**A03-08 · Normal phone photos are rejected as "too large"**
- Every upload is limited to 600 KB. A 3 MB and a 700 KB photo were both refused with: "File too large (max 600 KB). A phone photo or screenshot works best."
- A typical phone photo is 2–5 MB (SamMobile, March 2026; not measured on your customers' phones).
- Fix (M): shrink the photo inside the browser before upload, so the customer never sees a size error. Keep "Send documents on WhatsApp instead".
- Approval: none needed (nothing visible changes except that uploads work).
- Proof: `proof-08-…`; log `t02_umrah.log`.

**A03-09 · Error messages are broken on four forms**
- Contact form: leave a field empty or type a short number, press "Send on WhatsApp" — nothing happens and nothing is explained.
- Umrah visa form, step 1: a wrong number gives no message.
- Track: an empty box gives no message.
- All 19 visa application forms: "This file is larger than 600 KB — please choose a smaller file." is printed under every upload box before any file is chosen.
- Fix (S): one rule everywhere — messages hidden until needed, shown in the existing red style, with the cursor moved to the field that needs fixing.
- Proof: `proof-09a-…`, `proof-09b-…`; log `t08_errors.log`.

**A03-10 · Home page form: after "Check options" the result appears where the visitor is not looking**
- On four phone sizes, when the button is just above the bottom bar, 0 px of the result ("Your enquiry is ready — Continue on WhatsApp") is visible. On desktop it appears below the screen. The page does not scroll.
- The form also asks "Duration" for a visa or an air ticket, and never asks which country.
- Fix (S): one tap — rename the button "Send on WhatsApp" and open WhatsApp directly.
- Proof: `proof-10-…`; logs `t12_tool.log`, `t14_desktop.log`.

### Medium

**A03-11 · First screens give no way to act.** At 360 × 800 px (the most common phone screen in Pakistan, about 20% by StatCounter's November 2026 figures) the home page's main button is hidden behind the bottom bar, and the first price is three screens down. On pages people land on from Google the first button is far down the page: 5.5 screens on a city page (Lahore), 4.8 on a visa country page (UAE), 5.4 on Hotels. Fix (S): on the home page a one-line intro, one price line and two buttons; on every other page, that page's own button under the title. Proof: `proof-11-…`; log `t17_templates.log`.

**A03-12 · After every "Continue" the form jumps to the top of the page.** The big photo header fills the phone and the next step is off-screen — three times per booking. The payment step is 3.3 phone screens long. Fix (S): scroll to the step, not the page top; fold the bank list. Proof: `proof-12-…`.

**A03-13 · The booking form becomes wider than the phone from step 2.** 26 px too wide on a 360 px phone, 66 px on a 320 px phone. Fix (S). Proof: `proof-13-…`; log `t03_overflow.log`.

**A03-14 · On package pages the price bar covers the bottom navigation.** All five buttons are hidden under it, and a blank strip is left at the end of the page. Fix (S): stack them, or deliberately hide one. Proof: `proof-14-…`.

**A03-15 · The Umrah packages page works against itself.** The "Departure city" filter does nothing. Seven of the ten "Umrah packages" are tours. The filter panel pushes the first package 1.6 screens down. Fix (M): show the three packages first as a comparison; drop the filters; move tours to Tours. Proof: `proof-15-…`.

**A03-16 · Four service forms reject "+92…" and overseas numbers.** Hotels, flights, group tickets and transport accept only "03xx xxxxxxx". Elsewhere "0000000000" is accepted. Fix (S): one rule for every form. No approval needed. Proof: `proof-16-…`.

**A03-17 · The most visible WhatsApp buttons open an empty chat.** Home page main button, header "Enquire", menu, footer. Also 50 different button labels; "Download PDF brochure" opens WhatsApp; "Flights →" on the home page opens WhatsApp although a Flights page exists. Fix (S): a starting message on every button; four standard labels.

**A03-18 · The contact page promises "every enquiry gets a reference"; the form creates none.** There is no map link, no opening hours and no email address anywhere on the site. Fix (S): Call / WhatsApp / Open in Google Maps buttons at the top, hours, and keep or remove the promise honestly. Proof: `proof-18-…`.

**A03-19 · The Sign In page is live but not connected.** It replies "Preview: sign-in is not connected in this preview." Fix (S): remove it until real accounts exist. Proof: `proof-19-…`.

**A03-20 · Footer text touches the screen edge on phones and tablets**, on every page. Fix (S). Proof: `proof-20-…`.

**A03-21 · Tour prices are off-screen on the home page.** The tour list is a table wider than the phone; the price column is hidden and the links are 20 px tall (your buttons are 48 px). Fix (S): cards or rows. Proof: `proof-21-…`.

**A03-22 · Keyboard and screen-reader gaps.** Hidden panels can still be reached with the Tab key (six invisible stops on every page); open panels do not hold the cursor; errors are not announced; no "skip to content" link; heading levels skip on 80 pages. Fix (M), no approval needed. Proof: `proof-22-…`; log `t10_keyboard.log`.

**A03-23 · The phone's Back button leaves the booking form**, and leaves the page instead of closing the enquiry panel or menu. Fix (S), no approval needed.

### Low

**A03-25 · FAQ:** 24 questions in one list; 15 answers mention a page or guide without linking it.

**A03-26 · Seven small things:** unlabelled Ramadan price ranges; "tap the reference to copy it" does not copy; a bank account title breaks mid-word ("SMC-PRI / VATE"); the trip planner's button is greyed out with no reason given and its last screen says WhatsApp opened "automatically" when it never does; "How payment works" jumps to a photo; package cards state the length twice; a wrong sentence in the "no results" message.

---

## 4. The three journeys, step by step

### Journey 1 — Umrah package (phone)

1. **Home, first screen.** Headline and a paragraph of about 50 words. On a 360 px phone no button and no price. → *Fix:* A03-11.
2. **Tap "Packages" in the bottom bar.** Photo header, then search, sort and 12 filter buttons. First package 1.6 screens down; one filter is a dummy; tours are mixed in. → A03-15.
3. **Tap "View package".** Clear price box — good. The bottom navigation is hidden by the price bar. → A03-14.
4. **Tap "Enquire".** Not an enquiry: the booking form opens. Step 1 is light (travellers, WhatsApp number) — good. "Live URL" shows in the header. → A03-07, A03-03.
5. **Continue.** Page jumps to the top. Step 2: three uploads; a camera photo is refused; on a 360 px phone the form is cut off. "Send documents on WhatsApp instead" works — good. → A03-12, A03-08, A03-13.
6. **Continue.** Jump to the top again. Step 3: pay by bank and attach the receipt, or promise cash in Lahore. Three screens of bank details before the Submit button. → A03-07, A03-12.
7. **Submit.** "Booking received!" at once, with a temporary reference; the PDF says "Preview copy". → A03-02.
8. **"Track".** Not confirmed that a new booking is found. → A03-28.

*The route that works well today:* package page → "WhatsApp enquiry". Three taps from home, message already written.

### Journey 2 — Visa (phone)

**Visit visa, for example Dubai**
1. Home → menu → "Visas".
2. The list, twice. → A03-06.
3. UAE card: no fee, no documents, only "Enquire on WhatsApp". → A03-05.
4. WhatsApp opens with "I need a visit visa for UAE. Please share requirements and fees." — this works.
5. *Never seen:* the UAE fee page and the UAE application form.

**Umrah visa**
1. Home → "Umrah visa" card (screen 9 of 15) or footer "Umrah Visas".
2. Fees are clear — good. The form is 2.4 screens down.
3. Step 1: a wrong number gives no message. → A03-09.
4. Step 2: error text shown before any mistake; photo size limit. → A03-09, A03-08.
5. Step 3: pay first. → A03-07.
6. "Your application is with our team." **Nothing was sent.** → A03-01.

### Journey 3 — General enquiry (phone)

- **Home main button "WhatsApp Enquiry"** → an empty chat. → A03-17.
- **Home form "Check options"** → result hidden → second tap needed. → A03-10.
- **Bottom bar "Enquire"** → panel → works. But nothing is saved if the visitor does not press send in WhatsApp. → A03-29 (opportunity).
- **Contact page** → form 1.8 screens down → a missing field gives silence → when sent, WhatsApp opens with name, number and message, but no reference although one is promised. No map, no hours. → A03-09, A03-18.
- **Call** → the number in the top bar dials on every page — good. The tap area is only 29 px tall.

---

## 5. Proposed navigation for the whole site

This covers all 167 pages. It needs your eye before it is built (visual change), and the order should follow which services earn most (question 7).

**Small top bar:** phone number (tap to call) · WhatsApp · **Track my booking**.

**Header (desktop), six groups and one button:**
1. **Umrah** — Umrah packages (3) · Ramadan Umrah 2027 · By length (5, 7, 10, 14, 15, 21 days, family, short) · From your city (12) · Umrah visa · Umrah cost · Hajj
2. **Visas** — All visas · most-asked countries · Apply online
3. **Tours** — All tours (7) · Destinations (20)
4. **Flights & Hotels** — Flights · Group tickets · Hotels · Transport · Plan my trip
5. **Guides** — Umrah & travel guides (26) · FAQ
6. **About** — About us · Our office & contact · Cities we serve (12) · Payment methods · Refund policy · Terms · Privacy
- Button: **WhatsApp us**

**Phone menu:** the same six groups as rows that open, then Track my booking, Call, WhatsApp. Move "Install the app" to the footer.

**Phone bottom bar:** Umrah · Visas · **Enquire** (centre) · Tours · Menu.
(Today: Home, Packages, Enquire, Track, Contact. The logo already goes home; Track and Contact move into the menu and top bar.)

**Footer, four columns:** Umrah · Visas & Tours · Travel services · MavensFLY (About, Contact, FAQ, Guides, Track, and the four policies), then address and phone.

**Rules that keep every page reachable:**
- Breadcrumbs become real links.
- Every list page links to all its children: Umrah packages → 3 packages, 8 length pages, 12 city pages; Visas → 20 country pages; each country page → its application form; Tours → 7 tours and Destinations; Guides → 26 guides.
- The menu shows which section you are in.
- Remove `/account`; hide `/reviews` and `/news` until they have real content.

**One page per topic.** Several topics have more than one page, which will confuse the menu. I flag them for the content and SEO specialists to decide: Umrah visa has five pages; Ramadan has three; every service has a second "/services/…" twin; planning has two (`/plan` and `/travel-assistant`).

---

## 6. What I recommend, in order

**First, the things that mislead customers (most are small jobs):**
1. A03-01 — stop the Umrah visa form's false confirmation.
2. A03-03 — delete the developer notes; approve the policy wording.
3. A03-06 — remove the doubled lists.
4. A03-09 — repair error messages.
5. A03-02 — show success only after the save.

**Next, the things that block a willing customer:**
6. A03-08 — accept phone photos.
7. A03-10 — make the home form one tap.
8. A03-07 — add "reserve now, pay after confirmation"; fix the button names.
9. A03-12, A03-13, A03-16, A03-23 — booking form comfort on phones.

**Then, with your eye on the design:**
10. A03-04 and A03-05 — the new menus and the connected visa pages.
11. A03-11, A03-14, A03-15, A03-20, A03-21 — first screen, package page bars, packages page, footer, tour list.
12. A03-17, A03-18, A03-19 — WhatsApp messages and labels, contact page, account page.
13. A03-22, A03-25, A03-26 — accessibility and polish.

Two recommendations that are advice, not defects:
- **A03-24** — hide the empty Reviews and News pages until there is real content. Never fill them with invented reviews.
- **A03-27** — the Track result uses hotel wording ("tentative rate… confirming with the supplier") that would worry someone who has paid for a package. Reword it for package and visa bookings.

---

## 7. Opportunities

- **A03-29 — Save each enquiry before WhatsApp opens.** Add one field (WhatsApp number) to the enquiry panel. The saving code already exists and is switched off waiting for your decision. Staff could then follow up visitors who never pressed send.
- **A03-30 — Urdu for the key pages** (home, Umrah packages, one package, booking form, contact), if your staff confirm customers ask for it.
- **A side-by-side comparison of Economy, Executive and VIP** on the Umrah packages page (part of the fix for A03-15).

---

## 8. What I could not check, and what I would need

- **Anything on the live site beyond reading it.** I did not click or submit there. Form behaviour comes from identical files plus tests on the private copy.
- **What arrives in WhatsApp on a real phone.** I read the links and messages; I did not open WhatsApp.
- **Whether a new booking reference is found on the live Track page (A03-28).** *Needed:* you or the developer make one real test booking, try the reference on Track, then delete the test record.
- **Real phones and apps:** iPhone Safari, Samsung Internet, and the browsers inside Facebook, Instagram and TikTok. *Needed:* ten minutes on two or three real phones.
- **Screen readers** (TalkBack, VoiceOver) were not run.
- **Where visitors actually give up.** No Google Analytics or Microsoft Clarity access. *Needed:* access, or a free Clarity recording for two weeks.
- **Your own visitors' phone sizes and upload speeds.** I used country figures from StatCounter.
- **What staff see when an enquiry arrives** — another specialist's area.

---

## 9. Questions for the owner

1. Should customers pay before your team confirms the price? Today the package booking form requires it (or a promise of cash in Lahore).
2. Do you want online visa applications at all, or should every visa enquiry start on WhatsApp?
3. Has any customer said they applied for an Umrah visa on the website and heard nothing?
4. Is a customer account (sign in) planned? If not, the page should go.
5. What are the office opening hours? Is there a Google Maps pin for the Township office?
6. Do you have real reviews you may show (Google, or WhatsApp messages with permission)?
7. Which services earn most, in order? This sets the menu order.
8. Do customers use "Track" today?
9. Do customers ask for Urdu? Do relatives abroad often book or pay for family in Pakistan?
10. Does anyone use "Install the app"?
11. Should tours be bookable online like Umrah, or stay WhatsApp-only?
12. Can you stand behind "Government Registered", "24/7 human support" and "Secure checkout" exactly as written? They appear inside the booking and visa forms.

---

## Appendix A — usability checklist (ten standard rules)

| Rule | Verdict | Findings |
|---|---|---|
| Show what is happening | Weak | A03-02, A03-10 |
| Speak the customer's language | Mixed | A03-03, A03-17 |
| Let people go back | Weak | A03-23 |
| Be consistent | Weak | A03-09, A03-16, A03-17 |
| Prevent mistakes | Weak | A03-07, A03-08 |
| Show, don't make people remember | Weak | A03-04, A03-05 |
| Shortcuts for the confident | Good | WhatsApp buttons; A03-15 |
| Keep it simple | Good look, long pages | A03-06, A03-11 |
| Help people recover from errors | Weak | A03-09, A03-02 |
| Help and answers | Present but unlinked | A03-25, A03-04 |

## Appendix B — where the proof is

All my scripts, logs and screenshots:
`/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/03`

- Test scripts: `t01_nav.cjs` … `t17_templates.cjs`, `crawl.cjs`, `proof.cjs` in that folder.
- Outputs: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/03/logs`
- Page-by-page link data: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/03/crawl.json` and `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/03/reach.json`
- Screenshots (every `proof-…` name above, plus `.jpg`): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/03/shots`

The proof screenshots, one per finding:

| Finding | File in the shots folder |
|---|---|
| A03-01 | `proof-01-umrah-visa-form-says-received-nothing-saved.jpg` |
| A03-02 | `proof-02a-booking-received-shown-while-save-still-running.jpg`, `proof-02b-save-failed-page-jumps-to-top-no-error-in-view.jpg`, `proof-02c-visa-save-failed-still-says-application-received.jpg` |
| A03-03 | `proof-03a-refund-policy-placeholder-note-and-live-url.jpg`, `proof-03b-live-url-in-page-header.jpg`, `proof-26-planner-end-preview-note.jpg` |
| A03-04 | `proof-04-phone-menu-five-destinations.jpg` |
| A03-05 | `proof-05-visa-cards-no-fee-whatsapp-only.jpg` |
| A03-06 | `proof-06a-visa-list-starts-again-after-greece.jpg`, `proof-06b-faq-guides-with-web-addresses.jpg` |
| A03-07 | `proof-07a-request-a-quote-free-no-obligation.jpg`, `proof-07b-payment-step-two-choices-only.jpg`, `proof-07c-cannot-submit-without-receipt.jpg` |
| A03-08 | `proof-08-3mb-phone-photo-rejected.jpg` |
| A03-09 | `proof-09a-contact-empty-submit-shows-nothing.jpg`, `proof-09b-visa-form-errors-before-any-file-chosen.jpg` |
| A03-10 | `proof-10-home-form-after-check-options-result-hidden.jpg` |
| A03-11 | `proof-11-home-first-screen-360x800.jpg`, `proof-11b-umrah-hub-first-screen-360x800.jpg` |
| A03-12 | `proof-12-after-continue-page-is-back-at-top.jpg` |
| A03-13 | `proof-13-documents-step-wider-than-360px-screen.jpg` |
| A03-14 | `proof-14-price-bar-covers-bottom-navigation.jpg` |
| A03-15 | `proof-15-karachi-chosen-list-unchanged.jpg` |
| A03-16 | `proof-16-plus92-number-rejected-on-hotel-form.jpg` |
| A03-18 | `proof-18-contact-first-screen.jpg` |
| A03-19 | `proof-19-account-sign-in-not-connected.jpg` |
| A03-20 | `proof-20-footer-touches-screen-edge.jpg` |
| A03-21 | `proof-21-tour-prices-off-screen.jpg` |
| A03-22 | `proof-22-desktop-focus-is-inside-a-hidden-panel.jpg` |

Reference numbers on screen are random, so each screenshot and log shows a different one.

Evidence screenshots made for all specialists (first screen and slices of every page):
`/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`

Web sources read on 2 December 2026:
- StatCounter, phone screen sizes in Pakistan — <https://gs.statcounter.com/screen-resolution-stats/mobile/pakistan> (search: "StatCounter mobile screen resolution stats Pakistan 2026"). Shown for November 2026: 360x800 19.84%, 360x820 7.12%, 385x854 6.33%, 360x806 6.07%, 412x915 5.53%, 414x896 4.97%.
- SamMobile, typical phone photo size 2–5 MB — <https://www.sammobile.com/news/how-much-storage-do-photos-and-videos-actually-use/> (search: "average file size of a smartphone photo JPEG 12 megapixel MB").
- W3C, WCAG 2.2 "Target Size (Minimum)" — <https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum> (search: "WCAG 2.2 Understanding Success Criterion 2.5.8 Target Size (Minimum) 24 by 24 CSS pixels"). Read to check the rule; the small links found on this site are spaced far enough apart to pass it, so no finding rests on it.
