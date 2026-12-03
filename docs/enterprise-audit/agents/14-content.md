# Agent 14 — Content Strategy & Copywriting

Audit date: 3 December 2026. Site audited: the public website (`MavensflyHTML`, 174 pages).
Data file: `docs/enterprise-audit/agents/14-content.json` (14 issues, ids A14-01 to A14-14).

## 1. The short version

1. **The best writing on the site is plain and honest. Keep that voice.** Lines such as "we do not
   publish a figure we cannot stand behind" are worth more than any slogan.
2. **The facts need an owner's signature.** 99 different rupee amounts sit on 122 pages. None
   says when it was last checked. The one government fee I checked is out of date: the UK visa
   page says GBP 115; gov.uk says GBP 135 today (A14-01, A14-03).
3. **The refund terms contain no numbers**, and the Ramadan instalment offer has no
   cancellation terms at all (A14-02).
4. **The home page spends its first screen on a 54-word description with no price** (A14-04).
5. **The site makes promises a small team cannot always keep**: "never delays your visa",
   "answer within minutes", "24/7 human support" (A14-08).

Almost everything here is rewriting on pages that already exist. No new page is needed before
January.

## 2. What I looked at

- The visible text of all 174 pages (`evidence/main_text.json`), read family by family.
- Every "PKR" amount: where it appears and whether the same thing has two prices.
- Processing times for 13 countries, compared between the visa page and the application form.
- Reading level and sentence length. Whole-page numbers include menus and labels, so for
  guides, policies, About and the home opening I measured the article text only.
- Repeated sentences across pages, promise words, years, spellings and punctuation habits.
- The four policy pages and the instalment offer, read as a customer about to pay.
- The first screen of the home page on a phone (`home--mobile-fold.jpg`).
- Web, 3 December 2026: expected dates of Ramadan and Hajj 2027; the UK visitor visa fee.
- The roughly 270 issues already reported by colleagues, so that I do not repeat them.

## 3. What is working — keep it

| What | Evidence |
|---|---|
| An honest voice on the Umrah pages | 21-day page: "we do not publish a figure we cannot stand behind". Economy page: "No hotel name is promised on this page." |
| The three core Umrah prices never disagree | PKR 285,000 on 42 pages, 425,000 on 29, 695,000 on 29, always for the same package |
| City surcharges agree between page sets | Faisalabad 298,000; Multan and Peshawar 295,000 on both the Umrah city page and the agency city page |
| Flight, hotel and transport ranges agree | The cost page matches `/flights`, `/hotels` and `/transport` |
| The payment message is clear and identical everywhere | "if a page ever asks for card details, it is not us" on 19 pages |
| Ramadan dates are right and correctly hedged | "an estimated 8 February to 9 March 2027, subject to the sighting of the moon" |
| The Hajj page does not pretend to sell Hajj | "Explainer only — no Hajj packages sold here" |
| Guides are the easiest reading on the site | 18 words a sentence, reading ease 58 |
| Guide buttons carry the guide's title into WhatsApp | "I was reading your guide ... and have a question." |
| Visa times match between page and form | Identical in all 13 country pairs checked |
| A natural Roman Urdu answer exists | "Umrah ka kharcha kitna hai?" on the cost page and the FAQ |

## 4. What is wrong (verified)

Most important first. Full evidence and exact file lines are in the data file.

**A14-01 · High · UK visa fee is out of date.**
The page says "Visa fee approx GBP 115". gov.uk today: GBP 135 for 6 months, GBP 506 for
2 years. MavensFLY's all-in prices (PKR 55,000 and PKR 195,000) were built on the old fee. At
the page's own exchange rate the government fee alone is now about PKR 47,000 and PKR 176,000.
The US, Canada and Schengen fees and the Hajj numbers carry no date either; I did not check
those. Fix: re-price, and write "checked on <date>" beside every figure that belongs to someone
else.

**A14-02 · High · Refund terms a customer cannot apply.**
"A partial refund applies after deducting service charges" — no page says how much the service
charge is. "The agreed deposit" — no page gives a deposit. Refunds go "through the original
payment channel", but half the payment options are cash. The FAQ promises "exact terms per fare
and season"; there are none. The instalment page takes PKR 220,000 up front and never mentions
cancelling. (The "placeholder wording" notice on these pages is A01-08.) Fix: a short table with
the owner's real numbers, read by a lawyer.

**A14-04 · High · Home page opening.**
One paragraph of 54 words in two sentences, the hardest text on the site to read. No price. An
unsourced "about 2 million pilgrims" figure. Rewrite in section 6.

**A14-06 · Medium · Umrah visa tiers contradict the page.**
"Stay up to 90 days" at the top; then a "14-day Umrah visa" at PKR 32,000 and a "90-day" at
PKR 55,000. Nothing explains the difference. On eight pages.

**A14-07 · Medium · "19 countries" means two different lists.**
The visa list (20 cards) and the application forms (19) do not cover the same countries. Oman,
Sri Lanka, Vietnam and Cambodia have working forms and appear on no list. The number is on 35
pages.

**A14-08 · Medium · Promises that cannot always be kept.**
"never delays your visa" (20 pages), "answer within minutes" (27), "Secure checkout" and "24/7
human support" (22 form pages; there is no checkout), "no lead is ever dropped". The site's own
best line says the opposite: "No honest agency can guarantee a visa".

**A14-09 · Medium · FAQ answers that do not answer.**
10 of 23 answers talk about the website ("listed on its Umrah visa page") and none has a link.
"When is Ramadan 2027?" gives no date. "What should men and women wear in Ihram?" answers for
men only.

**A14-10 · Medium · Guides are good but very short.**
26 guides, 82 to 268 words each (middle value 182). "How to perform Umrah" is 176 words. No
links inside the text, no visible date, no mention of what MavensFLY sells.

**A14-11 · Medium · "2026" in 25 headings and questions.**
"Umrah prices 2026" on 20 pages, "in 2026?" on 5, and the Ramadan page says to book in "October
to December 2026". (Titles are A08-03.)

**A14-12 · Low · No house style.**
"travellers" 118 times, "travelers" 107. "enquiry" and "inquiry". "Turkey" and "Türkiye".
"installments". 1,717 long dashes, about two in every hundred words.

**Needs the owner — A14-03 · High · No price has a date.**
See the ledger below.

## 5. Figure ledger — for the owner to sign

I cannot confirm any figure. Please mark each line: correct / change to ___ / remove.
"Pages" is how many pages show the figure.

**Umrah packages (per person, four sharing)**

| Item | Figure on site | Pages | Note |
|---|---|---|---|
| Economy, 15 days | from PKR 285,000 | 42 | |
| Executive, 10 days | from PKR 425,000 | 29 | |
| VIP, 8 days / 7 nights | from PKR 695,000 | 29 | Address says `umrah-vip-7` |
| From Faisalabad | 298,000 / 439,000 / 712,000 | 2 | |
| From Multan, Peshawar | 295,000 / 435,000 / 709,000 | 4 | |
| 5, 7, 21 days | no price ("priced on WhatsApp") | 3 | See A08-06 |

**Ramadan 2027**

| Item | Figure on site | Pages | Note |
|---|---|---|---|
| First 10 days | PKR 450,000–650,000 | 10 | No days, hotel or room basis (A19-04) |
| Middle 10 days | PKR 550,000–750,000 | 1 | Missing from the home page |
| Last 10 nights | PKR 750,000–1,200,000+ | 10 | |
| Instalment offer, 21 days | PKR 550,000 = 220,000 + 6 × 55,000 | 1 | Same price for 3, 4 and 5 star (A01-04) |
| Dates | about 8 Feb – 9 Mar 2027 | 2 | Agrees with forecasts |

**Umrah visa only**

| Item | Figure on site | Pages | Note |
|---|---|---|---|
| "14-day" / "30-day" / "90-day" | PKR 32,000 / 38,000 / 55,000 | 12 | What do the days mean? (A14-06) |
| Processing | 3–7 working days | about 19 | |
| Stay | up to 90 days | 5 or more | Contradicts the 14-day and 30-day tiers |

**Tours (per person)**

| Tour | Figure on site | Pages |
|---|---|---|
| Baku, 5 days | from PKR 240,000 | 13 |
| Dubai, 5 days | from PKR 245,000 | 15 |
| Thailand, 7 days | from PKR 235,000 | 14 |
| Malaysia, 7 days | from PKR 265,000 | 14 |
| Turkey, 8 days | from PKR 320,000 | 14 |
| Maldives, 6 days | from PKR 385,000 | 10 |
| 4 Countries, 10 days | from PKR 475,000 | 9 |

**Visit visas (fee table on the country page; second figure on the same page in brackets)**

| Country | Table fee | Second figure on the page | Time |
|---|---|---|---|
| UAE | 27,000 / 40,000 / 44,000 / 61,000; child 10,000 / 15,000 | "20,000–32,000" for the 27,000 visa | 3–5 working days |
| Turkey | e-Visa 24,000; sticker 45,000 | "20,000–35,000"; "45,000–75,000" | 2–4 days; 10–15 working days |
| Azerbaijan | 18,000; urgent 26,000 | same | 3 working days; 3 hours |
| Malaysia | 20,000 | "12,000–22,000" | 3–5 working days |
| Thailand | 25,000 | "15,000–28,000" | 5–10 working days |
| Singapore | 28,000 | same | 5–7 working days |
| Indonesia | 18,000; B211 35,000 | "12,000–20,000"; "35,000–60,000" | up to 2 days; 5–7 days |
| Qatar | 26,000 | "15,000–30,000" | 3–7 working days |
| Egypt | 25,000 | "20,000–38,000" | 10–15 working days |
| China | 38,000 | "25,000–45,000" | 5–10 working days |
| Schengen | 42,000 | "total approx 45,000–70,000" (higher than the table) | 15–45 calendar days |
| France, Germany, Greece, Italy, Spain | none; banner "Approx. PKR 28,000+" | "total approx 45,000–74,000" | — |
| United Kingdom | 55,000; 2 years 195,000 | built on GBP 115; gov.uk says GBP 135 / 506 | 3–6 weeks |
| United States | 65,000 | "60,000–85,000"; USD 185 not checked | interview wait varies |
| Canada | 72,000 | "65,000–90,000"; CAD 100 + 85 not checked | weeks to months |

The two-prices-on-one-page problem is A19-07 and A15-19. It is listed here so the owner can
settle each line once.

**Flights, hotels, transport (indicative ranges)**

| Item | Figure on site |
|---|---|
| Return air fare, Pakistan to Jeddah or Madinah | PKR 150,000–230,000; one-way from about 75,000 |
| Makkah hotel per night | under 100 m: 55,000–120,000+; 100–300 m: 30,000–60,000; 300–800 m: 18,000–40,000; 1 km+: 8,000–18,000 |
| Madinah hotel per night | 12,000–70,000 (central 25,000–70,000) |
| Jeddah–Makkah sedan | PKR 15,000–25,000 |
| Makkah–Madinah sedan | PKR 45,000–70,000 |

**Hajj 2027 (the Ministry's figures, as quoted on the site)**

| Item | Figure on site |
|---|---|
| Places for Pakistan | 179,210 (107,526 government; 71,684 private) |
| Government scheme | PKR 1,200,000 long; PKR 1,300,000 short |
| Private packages | PKR 1.4 million to 3.75 million, 16 packages |
| Deadline | 30 November 2026 — passed (A08-04) |

**Company claims (reported in A01-11; listed for completeness):** "Trusted since 2014",
"10+ Years of Expertise", "10K+ Happy Travelers", "25+ Global Destinations", "24/7 Personal
Support", "Government Registered", "about 2 million pilgrims", "15-day credit facility" for
corporate clients.

## 6. What I recommend: five rewrites

Each uses only facts already on the site. **[OWNER]** marks what must be confirmed.

### 6.1 Home page, first screen (A14-04)

Now: "MavensFly Travel & Tours is a Pakistani travel agency for Umrah packages, Umrah visa
processing, international tours and visit visas. Pakistan sends about 2 million pilgrims for
Umrah every year — we make the journey simple with transparent pricing, WhatsApp support and
payment by bank transfer with receipt upload or cash at our office."

Proposed:

> **Umrah packages from Pakistan, from PKR 285,000**
>
> Flights, visa, hotels and transport in one price. We confirm your plan and price in writing
> before you pay. Pay by bank transfer or cash at our Lahore office. No card payments online.
>
> [ Get my price on WhatsApp ]   [ See Umrah packages ]

33 words, four sentences. **[OWNER]** Is PKR 285,000 still the from-price?

### 6.2 Umrah packages page, introduction (A14-05)

Now: "Umrah packages, all-in. Return airfare, visa, hotels and transport — one confirmed price
before you pay anything. Search, filter and sort below, then enquire on WhatsApp."

Proposed:

> **Umrah packages from Pakistan**
>
> Three packages. Every price includes return air fare, the Umrah visa, hotels in Makkah and
> Madinah, airport transfers and guided Ziyarat.
>
> - Economy: 15 days, from PKR 285,000
> - Executive: 10 days, from PKR 425,000
> - VIP: 8 days, from PKR 695,000
>
> Prices are per person, four sharing a room. Your own price depends on your dates, your city
> and your hotel. We put it in writing before you pay anything.
>
> Need 5, 7, 14 or 21 days? Tell us on WhatsApp and we will price it for your dates.

**[OWNER]** How many departure cities: the hub says 11, the package pages list 12 (A01-14).

### 6.3 Economy Umrah package, summary (A14-05)

Now: "The full Umrah journey at the most accessible price — flights, visa, hotels and transport
included."

Proposed:

> **Economy Umrah — 15 days, from PKR 285,000 per person**
>
> Our lowest-priced Umrah, with time in both holy cities. You fly to Jeddah, spend the first
> eight days in Makkah, travel to Madinah on day 9, stay there until day 14, and fly home on
> day 15.
>
> **Included:** Umrah visa, return air fare from Pakistan, hotels in Makkah and Madinah, airport
> transfers, shared transport, guided Ziyarat in both cities.
> **Not included:** meals unless your quote says so, travel insurance, personal spending.
>
> The price is for four people sharing a room. Your hotel and its distance from the Haram are
> written in your quote before you pay.

**[OWNER]** Is breakfast included? The cost page says yes, this page says no. **[OWNER]** Can
the usual hotel, or at least the distance band, be named? (A19-01)

### 6.4 Visa page, introduction (A14-05)

Now: "Visit visas, 19 countries. Documents checked before filing, so nothing is delayed by a
missing paper. Processing times and requirements are confirmed on enquiry — Umrah visas
typically take 3–7 working days."

Proposed:

> **Visit visas for Pakistani passport holders**
>
> We prepare and file your application and check every document first.
>
> - Dubai (UAE): from PKR 27,000 for an adult 30-day visa, 3–5 working days
> - Turkey e-Visa: PKR 24,000, 2–4 days
> - Malaysia: PKR 20,000, 3–5 working days
>
> Choose a country below for fees, documents and how to apply. We confirm your fee in writing
> before you pay. The embassy decides every visa; no agent can promise one.

All three fees and times are already on the country pages. **[OWNER]** Confirm them, and the
list of countries (A14-07).

### 6.5 About page, opening (A14-05)

Now: "At MavensFly Travel & Tours, we believe every journey should be smooth, spiritual and
unforgettable."

Proposed:

> **About MavensFLY**
>
> MavensFLY Travel & Tours is a travel agency in Township, Lahore. We arrange Umrah packages,
> Umrah and visit visas, flights, hotels and tours for customers anywhere in Pakistan.
>
> You can sit down with us at 3rd Floor, City Star Centre, or do everything on WhatsApp:
> +92 325 7359610.
>
> How we work: you tell us your dates and budget. We send a written plan and price. You pay
> only after you agree, by bank transfer or cash at our office. We never take card payments
> online.
>
> Mukhtar Ali, Founder & CEO

**[OWNER]** Add only what can be shown: the year the company started, the registration number
and who issued it, a photo of the founder and the office. Remove "10K+ Happy Travelers" and
"24/7" unless records support them (A01-11).

## 7. Scorecard by family

Grades: A = keep as is, B = sound, small fixes, C = needs a rewrite pass, D = rework or merge.
"Shared" is the share of sentences that also appear on three or more other pages.

| Family | Pages | Grade | Main point |
|---|---|---|---|
| Home | 1 | C | Good body. First screen: 54 words, no price (A14-04) |
| Umrah hub, cost, visa help | 3 | B | Cost page is the best page on the site. Hub opening is weak |
| Umrah package pages | 3 | B- | Clear inclusions. No hotel or dates. 37% shared |
| Umrah duration pages | 8 | C | 46% shared. Three are pages for lengths that are not sold |
| Umrah city pages | 12 | B- | Price in the first lines on all 12. 29% shared. Local claims need confirming (A13-12) |
| Ramadan pages | 2 | C+ | Dates right. Ranges lack days and hotel. No instalment terms |
| Hajj | 1 | C | Honest explainer. Deadline has passed (A08-04) |
| Visa country pages | 20 | B | Specific: fees, documents, refusal reasons. Two prices per page |
| Visa hub | 1 | D | Hides the fees the country pages publish |
| Visa and booking forms | 22 | C | "Secure checkout", "24/7" (A14-08) |
| Tours | 8 | B- | Price up front on all 7. No dates. 24% shared |
| Destinations | 21 | C+ | Pleasant travel writing. A price in the opening on 1 of 21. Same closing line on 20 |
| Guides | 27 | C+ | Voice A, depth D: 82–268 words each |
| Flights, hotels, transport, group tickets | 4 | B | Real ranges and named hotels by distance |
| Services | 9 | D | 255 words on average, 43% shared, repeat other pages (A07-18) |
| City agency pages | 12 | D | No price in the opening on any. 11 claim a local office (A13-01) |
| About | 1 | D | Brochure language, unproven numbers |
| Contact | 1 | B- | Short and clear. Promises a reference the form does not give |
| FAQ | 1 | C- | 10 of 23 answers do not answer (A14-09) |
| Policies | 4 | D | No numbers, college reading level, "placeholder" notice |
| Reviews, News, Account | 3 | — | Empty. Hide until real (A03-24, A03-19) |

Reading level, article text only: guides 18 words a sentence (ease 58, about school grade 10);
refund policy 20 words (ease 33); About 20 words (ease 34); home opening 25.5 words (ease 27).
Higher ease is easier; 60 and above suits a general reader.

Buttons: 52 different WhatsApp button labels across 1,098 links (A03-17 covers the detail).
The style sheet below fixes this with one rule.

## 8. House style sheet (A14-13)

**Voice**
- A Lahore team talking to a family. "We" and "you".
- Short sentences. One idea each. Aim for 15 words or fewer.
- Say the thing. No "seamless", "unforgettable", "tailored", "curated", "embassy-grade".
- If we do not know or cannot promise, say so. That is the brand.

**Words**

| Use | Not |
|---|---|
| MavensFLY (company: MavensFLY Travel & Tours) | MavensFly, Mavens FLY, Mavensfly |
| pilgrims (Umrah, Hajj); travellers (everything else) | travelers, guests, clients |
| enquiry, enquire | inquiry |
| instalment | installment |
| Turkey | Türkiye |
| Makkah, Madinah, Umrah, Hajj, Ziyarat, Haram | Mecca, Medina |
| e-visa | evisa, eVisa |
| WhatsApp | whatsapp, Whatsapp |
| we reply during office hours | 24/7, within minutes |
| checked before filing | never delays, guaranteed |
| bank transfer or cash | secure checkout |

**Prices**
- Write "PKR 285,000 per person". Comma for thousands. No "Rs", no "/-".
- Every price says what it includes and the room basis (four sharing).
- "From" once per price, and say what makes it rise: dates, city, hotel.
- One price per thing. A fixed fee or a range, never both on one page.
- Under every price table: "Prices checked on 3 December 2026."
- A figure that belongs to someone else names the source and the date: "UK government fee
  GBP 135, checked on gov.uk on 3 December 2026."

**Dates**
- "8 February 2027". Month in words, year included.
- Islamic dates: "expected, depends on the moon".
- No year in a heading unless the year is the subject (Ramadan 2027 yes; "Umrah prices 2026"
  no).
- No advice tied to a month that will pass ("book in October").

**Claims**
- Nothing that cannot be shown with a document. No "best", "trusted", "leading", "No. 1".
- A number about the company needs a record behind it. A number about the world needs a
  named, dated source.
- Registration: give the number and who issued it, or do not mention it.

**Buttons and links**
- A button says what happens next: "Get my price on WhatsApp", "Apply for this visa",
  "See the 15-day package".
- One wording per action across the site.
- When you name another page, link to it.

**Punctuation**
- Full stops over long dashes. At most one long dash in a paragraph.
- British spelling.

## 9. Opportunity: the next eight weeks (A14-14)

Season dates. Source: Khaleej Times, 22 August 2026, quoting the UAE's Astronomy Centre
(https://www.khaleejtimes.com/uae/ramadan-eid-al-fitr-eid-al-adha-2027-likely-dates), found by
web search on 3 December 2026. Ramadan is expected to start on 8 February 2027. Eid al-Fitr on
9 or 10 March. Day of Arafah (Hajj) on 15 or 16 May. Eid al-Adha on 16 or 17 May. All depend on
the moon.

Search volumes were **not measured**; no keyword tool or Search Console is connected. The
"search need" column is the question a customer is asking, not a number.

| Week | Write | Search need | Address |
|---|---|---|---|
| 1 · 3–9 Dec | Owner signs the ledger. Fix UK fee. Add "Prices checked on". New home opening | "Umrah package price Pakistan" | `/`, `/visas/united-kingdom` |
| 2 · 10–16 Dec | Days, hotel class and room basis for each Ramadan range. Last date to book. Instalment terms | "Ramadan Umrah 2027 price" | `/ramadan-umrah-packages-2027`, `/ramadan-offer` |
| 3 · 17–23 Dec | Hub opening and three package summaries | "15 days Umrah package, what is included" | `/umrah-packages`, `/package/umrah-*` |
| 4 · 24–30 Dec | Take "2026" out of 25 headings and questions. Refresh the cost page, English and Roman Urdu | "Umrah cost from Pakistan", "Umrah ka kharcha" | 22 pages, `/umrah-cost-from-pakistan` |
| 5 · 31 Dec–6 Jan | Rewrite 23 FAQ answers. Refund page as a table | "Can I cancel", "Umrah visa fee" | `/faqs`, `/info/refund-policy` |
| 6 · 7–13 Jan | Visa opening with fees. Cards for Oman, Sri Lanka, Vietnam, Cambodia if offered | "Dubai visa price", "<country> visa from Pakistan" | `/visas`, new `/visas/<country>` |
| 7 · 14–20 Jan | Deepen four guides: Umrah in Ramadan, visa requirements, health and vaccinations, Umrah for women | "Umrah visa requirements", "Umrah in Ramadan tips" | `/guides/...` |
| 8 · 21–27 Jan | About page. Four more guides. A dated "last places for Ramadan" note. Hajj page for those who missed the deadline | "Hajj 2027 Pakistan what now" | `/about`, `/hajj-packages` |

After Ramadan: Umrah in Shawwal and summer tours, then Hajj in mid-May.

## 10. What I could not check

- **Whether any price or fee is correct.** Only the owner can say. I checked one government
  fee (UK). The US, Canada, Schengen and Hajj figures were not checked.
- **Search demand.** No keyword tool, Search Console or analytics is connected.
- **Whether the policies are legally sound.** That needs a lawyer.
- **Whether the religious guidance is correct.** That needs a qualified reviewer.
- **The Roman Urdu**, beyond noting where it is. There is no Urdu-script text to review.
- **WhatsApp replies, quotations and social posts.** Not in the evidence.
- Nothing was clicked or submitted on the live site.

## 11. Questions for the owner

1. Are PKR 285,000, 425,000 and 695,000 today's from-prices? When were they last checked?
2. What is the difference between the 14-day, 30-day and 90-day Umrah visa?
3. UK visa: gov.uk now lists GBP 135 and GBP 506. What should PKR 55,000 and 195,000 become?
4. On cancellation: how much is the service charge? How much is the deposit? How is cash
   refunded? What is the longest a refund can take?
5. Instalment offer: what if a customer cancels or misses a payment? Must all six be paid
   before travel?
6. Do you handle visas for Oman, Sri Lanka, Vietnam and Cambodia?
7. Is breakfast included in the Economy package?
8. What hours does the team answer WhatsApp, and how fast in practice?
9. What is the source for "about 2 million pilgrims"? May it be removed?
10. Which company facts can be shown with a document: founding year, registration number,
    number of travellers?
11. Who checks prices each month, and who approves new wording?
12. Who can review the religious guidance before the guides are expanded?
