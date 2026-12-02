# Agent 02 — Branding & Corporate Identity

Audit date: 2 December 2026. Data file: `02-brand-identity.json` (12 issues).

## The answer in five lines

1. MavensFLY **looks** like one company. Same navy and blue, same two typefaces, same phone number on every page. Keep all of it.
2. It does not yet **read** like one company. The name is spelled three ways on the first screen of the home page.
3. The most serious finding is off the website: the **quotation** a customer receives shows two other phone numbers, a Gmail address and "JazzCash / EasyPaisa". The website shows none of these and warns customers that payment details never change by message. (A02-01)
4. "Government Registered" appears **360 times** and gives a customer nothing to check. The legal name beside it does not match the bank account titles. (A02-02)
5. Almost every fix is a decision by you, written once on one page, then applied everywhere. That page is at the end of this report.

## What I looked at

- Every spelling of the name in all 174 page files, the scripts, the app manifest and the staff console code.
- Every logo and icon file, opened and measured.
- Colours and typefaces: the style sheet, the values a real browser rendered, and the console's own colour definitions.
- Tagline, service descriptions and tone of voice on the home page, About, Contact, the footer and the hidden data for search engines.
- Every place "Government Registered" and similar trust wording appears.
- Phone, WhatsApp, email and social addresses, on the site and in the documents the console prints (read in code).
- Three web searches for the brand name, the company's job-board profile, and one public licence list.
- Screenshots of home, About and Contact on phone and desktop.

## What is working — keep it

| What | Evidence |
|---|---|
| One colour scheme, exactly the stated brand: navy #102748, blue #004577, ice blue #0E7BDA | `site.css` lines 5–9; the same three are the colours actually rendered (`SWEEP.md`, "Design language"); the console uses the same values |
| Two typefaces only, Nunito for text and Montserrat for headings | 615,709 and 36,939 characters rendered; a stray 2,889 in Arial is covered by A04-08 |
| One phone number, written one way | 1,098 WhatsApp links and 388 call links, all +92 325 7359610 |
| A well-made share image | `og-image.png`, 1200 × 630, white logo on navy |
| A plain, honest voice | "Talk to a person, not a form." · "No honest agency can guarantee a visa" · "if a page ever asks for card details, it is not us" |
| Respectful, consistent wording | "Makkah" 221 times, "Madinah" 242, never "Mecca" or "Medina"; "PKR" 893 times, never "Rs"; "WhatsApp" 788 times, never misspelled |
| Logo description for screen readers identical on all 168 pages | "MavensFLY Travel & Tours", 355 uses, no variant |
| A real office photo with the company banner, and a named founder | `assets/office.jpg`; `about/index.html` line 164 |
| The logo drawing itself | Clean and distinctive at large sizes. Do not redraw it. |

## Consistency table

Counts are from the site's files on 2 December 2026 unless a colleague's issue is named.

| Element | Variants found | Count | Recommended single form |
|---|---|---|---|
| Name, text a visitor reads | MavensFLY | 981 uses, 168 pages | **MavensFLY Travel & Tours** (short: MavensFLY) |
| | MavensFly | 126 uses, 60 pages | retire |
| | MAVENS FLY (bank titles) | 38 uses, 19 pages | keep, it is the bank's wording |
| | pages showing more than one spelling | 79 pages | 0 |
| Name, hidden tags (titles, share tags, search data) | MavensFly / MavensFLY | 1,367 / 430 | MavensFLY |
| Name in the logo | Mavens FLY · TRAVEL AND TOURS | every logo file | unchanged, logo only |
| Name on an installed phone icon | MavensFLY (iPhone) / MavensFly (Android) | 168 pages / manifest | MavensFLY |
| Name in the console | MavensFly 411, MavensFLY 47, Mavens Fly / FLY 7 | code and documents | MavensFLY in anything a customer sees |
| Legal name | MavensFly Travel And Tours Pvt Ltd | 206 uses, 167 pages | exactly as on the certificate — owner to supply |
| | … (Pvt) Ltd | 1 page, plus invoices | |
| | bank titles: … (SMC-PRIVATE) and … SMC PVT LTD | 19 pages each | |
| Tagline | Where Devotion Meets Destination | hidden data on 167 pages; visible on 3 | show it in the footer, or retire it |
| Service line | 7 different lists (A02-05) | — | "Umrah packages · Visas · Tours · Air tickets" — owner to confirm |
| Trust line | Government Registered | 360 uses, 168 pages | "Registered with ‹body› — No. ‹number›" — owner to supply |
| | Pvt Ltd company (payment badge) | 22 pages | replace with the registered name |
| Phone on the website | +92 325 7359610 | 1,486 links | unchanged |
| Phone on quotations | two other mobile numbers | every quotation | owner decides; list on Contact if real |
| Email | none on the site; a domain address on invoices; a Gmail on quotations | — | one address on the company domain |
| Social names | numeric Facebook address; `mavensflytravelandtours`; `mavensflytravel` | hidden data on 167 pages, 0 visible links | one handle on all three if still free |
| Address | six forms | see A13-08 | see A13-08 |
| Colours | navy, blue, ice blue | consistent | unchanged; rename the "gold" labels (A02-10) |
| Spelling | enquiry 91 / inquiry 4 | | enquiry |
| | traveller 134 / traveler 119 | | traveller |
| | centre 78 / center 14 | | centre |
| | e-visa 138 / eVisa, E-Visa 40 | | e-visa |
| | Turkey 100 / Türkiye 4 | | Turkey |
| WhatsApp greeting | "Assalam-o-Alaikum," 160 / "Assalam o Alaikum!" 71 | | Assalam-o-Alaikum, |
| Copyright line | © 2026 typed into 168 pages | | set by one script line (A02-09) |

## What makes the brand feel premium today

- **Colour discipline.** Navy bars, white space, one accent blue. `home--desktop-fold.jpg`.
- **The share card.** `og-image.png` is the best single piece of branding the company has.
- **Honest small print** next to the buttons: "No payment is taken online…". `home--desktop-fold.jpg`.
- **The founder's message** on a navy card and the **office photo with the banner**. `about--mobile-s04.jpg`.
- **One phone number**, top left of every page. `home--mobile-fold.jpg`.

## What cheapens it

| What | Where to see it | Issue |
|---|---|---|
| Three spellings of the name on one screen | `home--mobile-fold.jpg` (logo, blue label, first sentence) | A02-03 |
| Logo's second line is an unreadable strip on phones | `home--mobile-fold.jpg`, `about--mobile-fold.jpg` | A02-04 |
| Browser-tab icon is a piece of an aeroplane on a white square | `favicon.png` | A02-04 |
| A stock-photo credit on the first screen of 96 pages ("photo: Konevi / Pexels", "not a MavensFLY group") | `home--mobile-fold.jpg` | A02-12, A04-06 |
| "Live URL: /about" printed in the banner | `about--mobile-fold.jpg` | A08-11 |
| Big numbers with no proof (10+, 10K+, 25+, 24/7) | `about--mobile-s02.jpg` | A01-11 |
| Brochure phrases on the About page | `about--mobile-fold.jpg`, `about--mobile-s05.jpg` | A02-06 |
| Footer text touching the edge of the screen | `home--mobile-s18.jpg` | A03-20, A04-05 |
| "Government Registered" as an 11-pixel line with nothing behind it | `home--mobile-fold.jpg` | A02-02, A04-18 |

## What is wrong (verified)

### A02-01 — High — Quotations carry a different identity from the website
The console's quotation documents use a built-in company profile: address "Lahore, Pakistan", two mobile numbers that appear nowhere on the website, a Gmail address, and the note "bank transfer / JazzCash / EasyPaisa (account details shared on request)". Invoices from the same console print a third set: the full office address and an address on your own domain. The website says customers pay only into the accounts on its page and that details never change by message.
*Why it matters:* this is the pattern your own safety note teaches customers to distrust.
*Fix:* you confirm one set of details; both document types read it. Read in code; I did not print a PDF.

### A02-03 — Medium — The name is written three ways on the first screen
Logo: "Mavens FLY". Blue label: "MavensFLY Travel & Tours — Lahore". First sentence: "MavensFly Travel & Tours is…". 79 pages mix spellings in their visible text. An installed phone icon is named "MavensFLY" on iPhone and "MavensFly" on Android.
*Fix:* one rule, below. Colleagues counted the same problem for Google listings (A13-07) and page titles (A08-13).

### A02-04 — Medium — One logo drawing is used at every size
- Phone header: the line "TRAVEL AND TOURS" is about 5 px tall. Unreadable.
- Browser tab: a 32 px fragment of the aeroplane, no letters, white square.
- Phone home-screen icon: the whole logo shrunk; the name is under 7 px tall.
- The navy logo file is a 568 px cut-out with a pale glow around the letters. No vector original exists in either repository.

*Fix:* get the designer's original file and make three versions: full logo, one-line logo, square symbol on navy. Screenshots for your approval first.

### A02-05 — Medium — The tagline is hidden and the service list keeps changing
"Where Devotion Meets Destination" is told to search engines on 167 pages and shown to customers on 3. The company is described by seven different service lists, on the home page, footer, share image, About page, quotations, office banner and search data. Hajj is in one; tours are in three; air ticketing is in three.

### A02-06 — Medium — Two voices
Most pages are plain and honest. The About page switches to stock brochure language: "Your Trusted Travel Partner", "the region's most trusted", "seamless", "luxury tours", with American spelling. Two spelling systems run side by side across the site (see the table).

### A02-07 — Low — Contact identity is split
No email on the site; two different addresses on documents; three social profiles with three different names, none linked from a page. I could not open the profiles themselves.

### A02-09 — Low — "© 2026" is typed into 168 pages
It will be wrong on 1 January 2027, thirty days after this audit.

### A02-10 — Low — The brand blues are filed under the name "gold"
Nothing looks wrong, but the labels mislead whoever edits next. Invoices and vouchers also use a fourth blue (#1E78C8) that is not a brand colour.

## Needs your facts

### A02-02 — High — "Government Registered" names no register
What a sceptical customer **can** check today: the phone number, the office, and that the bank account title contains "Mavens Fly Travel and Tours".
What he **cannot** check: which government body, any registration or licence number, the exact registered name.

| Where it appears | Count |
|---|---|
| Top bar | 168 pages |
| Footer sentence | 168 pages |
| Banner pill | 15 pages |
| "Status" row | home, About, Contact |
| Badge "Pvt Ltd company" on the payment step | 22 pages |
| "Is MavensFly a registered travel agency in ‹city›?" | 24 times, 12 pages |
| "As a registered travel company we file your Nusuk application" | 6 pages |
| Share image | 1 image, used by 167 pages |

The site says "Pvt Ltd". The two company bank accounts shown on the payment step say "SMC-PRIVATE" and "SMC PVT LTD". So the screen that asks for money shows two versions of the company name.

One public list a careful customer could open — the Punjab Department of Tourist Services "renewed" licence list (12 pages, dated 27 Feb 2026, 398 rows, downloaded 2 Dec 2026) — has no row containing "Maven". This proves nothing by itself. It is one list, and your claim may refer to company registration, which is a different register. I am not judging whether the claim is true. I am saying what a customer would see.

*Fix:* send the certificate details. The line becomes "Registered with ‹body› — No. ‹number›", shown once in the footer, once on About and Contact, and once beside the bank details, with the exact registered name.

### A02-08 — Medium — A name search shows a job advert
Three searches on 2 December 2026, from a US-based search tool, not Google Pakistan:

| Query | What appeared |
|---|---|
| `"MavensFLY" Travel & Tours Lahore` | Only the company's job-board profile; then Expedia, TourRadar, flydubai |
| `"Mavens Fly" Travel and Tours Lahore Township` | The same job-board profile; a government licence list; hotel sites |
| `mavensflytravel.com` | Nothing from the company's own website |

The job-board profile spells the name "Mavensfly Travel and Tours", says "Founded January 2022" (the site says "Trusted since 2014", see A13-15) and advertises a sales job at PKR 20,000–30,000 plus commission. What Google shows in Pakistan: not measured. Please search on your own phone and send screenshots.

## What I recommend

### A02-11 — Approve a one-page brand rule sheet
There are no written brand rules in either repository. Every inconsistency above comes from that gap. The sheet is below. Correct it, approve it, and it becomes `docs/BRAND.md`.

## Opportunity

### A02-12 — Make the real people and the real office the brand
The site promises "a person, not a form" and shows stock photos with disclaimers. Real material only, with consent: your photograph beside your message, the office entrance and signboard, the registration certificate, the first names and faces of the staff who answer WhatsApp. Keep the honest photo credits, but at the foot of the page.

## Brand rule sheet for approval

Items marked **[owner]** need your answer before they are final.

**1. Name**
- In text: **MavensFLY Travel & Tours**. Short form: **MavensFLY**. **[owner to confirm]**
- "Mavens FLY" as two words appears only inside the logo.
- Never "MavensFly", "Mavensfly", "Mavens Fly" in anything a customer reads.
- Legal name: exactly as on the registration certificate. Used only in the footer line, the "Company details" block, the payment step, invoices and legal pages. **[owner to supply]**
- "&" in text. The logo keeps "AND".

**2. Logo**
- Full two-line logo: only at 60 px tall or more (desktop header, documents, share card).
- One-line logo (name and plane, no second line): phone header, footer, anything under 60 px.
- Square symbol, white on navy: browser tab, app icon, social profile pictures.
- Navy logo on white or very pale backgrounds. White logo on navy or on a darkened photo. Never on a busy photo without a dark layer.
- Clear space around the logo: the height of the letter "M" on every side.
- Do not stretch, recolour, add a glow or redraw it.
- Master file: vector, kept by the owner. **[owner to obtain from the designer]**

**3. Colour roles**
- Navy **#102748**: headings, body text on white, top bar, footer, main buttons.
- Blue **#004577**: secondary surfaces, shadows, gradients with navy.
- Ice blue **#0E7BDA**: links, highlights, small labels on white, focus rings. Not for long text.
- White and pale blue-grey (#F2F6FC) for backgrounds.
- WhatsApp green only on WhatsApp buttons (see A04-13).
- No other hue without a decision (see A04-19 on seasons and tiers).

**4. Type**
- Headings: Montserrat, bold. Body: Nunito.
- Sentence case for headings. No full stop after a heading unless it is a full sentence.
- Sizes: follow the scale proposed in A04-14.

**5. Voice**
1. Speak as "we" to "you".
2. Short sentences. One idea each.
3. Say what is included and what is not.
4. No superlative without a number or a name behind it. No "trusted", "seamless", "luxury", "best".
5. Never promise what no agent controls: visa approval, appointment slots, Haram entry.

Spelling: British. enquiry, traveller, centre, e-visa, Turkey, Makkah, Madinah, Umrah, Hajj, WhatsApp, PKR.
Greeting in WhatsApp templates: "Assalam-o-Alaikum,".

**6. Trust line**
- Form: "Registered with ‹body› — No. ‹number›". **[owner to supply]**
- Until a number can be shown: "Government Registered" only, once in the footer, once on About and Contact. No "licensed", no "certified", no "secure checkout", no "bank-verified".
- No figure for years, travellers or destinations without evidence you can show (A01-11).

**7. Tagline and service line**
- Tagline: "Where Devotion Meets Destination" — shown under the footer logo and on the share image, or retired. **[owner to decide]**
- Service line, always in this order: "Umrah packages · Visas · Tours · Air tickets". **[owner to confirm]**

**8. Contact details — one set, everywhere**
- Phone and WhatsApp: +92 325 7359610.
- Any other number a customer may be given is listed on the Contact page. **[owner]**
- Email: one address on mavensflytravel.com. **[owner]**
- Address: the single form in A13-08, once you confirm it against the map pin.
- Payment: only what the website's payment page lists. **[owner: JazzCash / EasyPaisa, yes or no]**
- Social: one handle and the square symbol on every profile. **[owner]**

## What I could not check, and what would be needed

| Not checked | Why | What would settle it |
|---|---|---|
| Facebook, Instagram, TikTok profiles | Login wall, "too many requests", empty page | A screenshot of each from your phone |
| Google Business Profile and Google results in Pakistan | No account connected; my search tool is US-based | Screenshots of a name search on your phone |
| WhatsApp Business profile | Only visible from a phone | A screenshot of the profile screen |
| Quotation, voucher and invoice PDFs as printed | I read the code; printing needs a console login | One sample of each |
| Printed material and the signboard | Only one office photo exists | Photos |
| Trade mark registration of the name or logo | Not searched | A search at the Intellectual Property Organisation of Pakistan |
| Whether any claim is true | Outside my brief | Your certificates |
| Original logo files | Not in either repository | From you or your designer |

## Questions for the owner

1. How do you want the name written in text: "MavensFLY", "MavensFly" or "Mavens FLY"?
2. What is the exact company name on your registration certificate? Is it a single-member company (SMC)? What is the number?
3. What does "Government Registered" refer to: company registration, a tourist-services (DTS) licence, or both? Can you send a photo of each certificate?
4. Are the two mobile numbers on quotations current company lines? Should customers see them?
5. Do you accept JazzCash or EasyPaisa?
6. Which one email address should customers see?
7. Do you have the original logo file from your designer?
8. Is "Where Devotion Meets Destination" still your tagline, and should customers see it?
9. In one line, what do you sell, in order of importance?
10. May your photograph, and your staff's first names and photographs, go on the About page?
11. What are the exact names on your Facebook, Instagram, TikTok and WhatsApp Business profiles today?
