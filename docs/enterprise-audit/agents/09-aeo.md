# Agent 09 — Answer Engine Optimization

MavensFLY Travel & Tours · audited on 3 December 2026

## The answer in one minute

**The question:** when someone asks something MavensFLY can answer, is the answer on the site in a form that an answer box, a voice assistant or an AI summary can lift cleanly?

- **The raw material is there.** 298 questions with answers on 74 pages. The main prices and the Umrah visa time are the same on every page. AI crawlers are allowed in and receive the pages.
- **Two pages already do it right.** The Umrah cost page gives the answer first, then tables. The Hajj page dates and sources its figures. Copy these two.
- **The guides do not.** All 26 guides open with a slogan. The short, direct answer for each one is already written, but it sits in hidden data that visitors never see.
- **One important question is asked and not answered.** "Do women under 45 need a mahram for Umrah?" gets "mahram details per current policy". Two guides say a mahram is not required.
- **Nothing is dated.** No price, fee or rule on the site says when it was last checked. Some rules may have changed this season (visa validity, vaccination proof). Only you can confirm them.
- **FAQ markup no longer earns anything in Google.** Google stopped showing the expandable-question display for all sites on 7 May 2026. The gain is in visible answers, not in hidden data.

Nothing here guarantees an answer box or an AI mention. It makes the site quotable; it does not make Google quote it.

## What I looked at

- All 300 questions in the hidden "FAQ data" on 83 pages, compared with each other for conflicts, dates, figures and length.
- All 298 visible question rows, and every question on the FAQ page, read in the files.
- Every page by script: length of the opening line, headings, question headings, tables, numbered lists, dates.
- All 26 guides, the cost page, the Ramadan, Hajj and Umrah visa pages, and the 20 visa pages.
- Whether the main facts agree across pages: prices, visa fee and time, mahram, documents, Ramadan dates, vaccinations.
- Google's current public documentation on FAQ, HowTo, featured snippets, AI features and llms.txt (read 2 December 2026).
- Nine web searches on 3 December 2026 to collect how people phrase their questions.

## What is working — keep it

1. **The cost page is a model answer page.** `/umrah-cost-from-pakistan` opens with 48 words that state the price, the package and what is included. Two tables follow. Then the same answer in Roman Urdu under the heading "Umrah ka kharcha kitna hai?".
2. **The Hajj page dates and sources its figures.** "…as announced by the Ministry of Religious Affairs in August 2026", under the heading "How much does Hajj cost from Pakistan?".
3. **Core facts agree.** PKR 285,000 / 425,000 / 695,000 never vary (285,000 appears on 42 pages). "3–7 working days" for the Umrah visa is worded the same on 21 pages. The Umrah visa fees are the same on 13 pages.
4. **The Ramadan 2027 page** answers nine questions directly, gives dates "subject to the sighting of the moon" and labels its prices "Indicatively".
5. **Every visa page opens with the three facts people ask for:** visa type, processing time, length of stay. Then a fee table and a documents list.
6. **Answers are plain text in the page.** No script is needed to read them.
7. **AI answer engines are let in.** `robots.txt` names GPTBot, ChatGPT-User, PerplexityBot, ClaudeBot and others as allowed, and each receives the full page (status 200).
8. **No page blocks snippets.**
9. **The honest tone.** "No fixed 21-day price is published", "Rates are confirmed before booking", "No slot can be guaranteed by MavensFLY or by any agent". Keep it.

## What is wrong (verified)

### High

**A09-01 — All 26 guides open with a slogan; the direct answer is in hidden data.**
The first line under the heading is 4 to 11 words: "What is actually needed, and what is not", "The four pillars of Umrah explained simply". Each file also holds a ready summary of 37 to 87 words that answers the topic, but only in data for machines. On 22 of 26 guides that summary's first sentence appears nowhere on the visible page. The guides have no tables, no numbered lists, no dates and no visible questions.
*Fix:* show the existing summary as the first paragraph. Turn label headings into the question ("The documents" → "What documents do Pakistanis need for an Umrah visa?"). No new facts needed.

**A09-02 — The mahram question is asked and not answered; two guides say the opposite.**
`/umrah-visa-assistance` asks "Do women under 45 need a mahram for Umrah from Pakistan?" and answers "For women under 45: mahram details per current policy." The same phrase sits in the document lists on four more pages. The guides say "Women no longer require a mahram under current Saudi rules". The same pages also give three different document lists.
*Fix:* you tell us the rule your office applies today and when you last checked. Then one answer that starts with yes or no, used word for word on all seven pages.

### Medium

**A09-03 — FAQ page: "When is Ramadan 2027?" is not answered; 14 of 24 answers send the reader elsewhere, with no link.**
The FAQ page says "Ramadan 2027 departure dates are confirmed when you enquire". The Ramadan page answers the same question with dates. Several answers start with "The documents list is published on MavensFLY's Umrah visa page…" instead of the list. "What should men and women wear in Ihram?" answers for men only.
*Fix:* first sentence = the answer, in "we" voice; then one link to the fuller page.

**A09-04 — Visa pages: the fee in the question block differs from the fee table on 11 of 19 country pages.**
Canada: table PKR 72,000, answer "approx PKR 65,000–90,000". UAE: table PKR 27,000, answer "approx PKR 20,000–32,000". The question block is the part most likely to be lifted. Also: 14 answers are six words or fewer ("30 or 60 days.") and "What documents are required?" never names the country. (Colleagues A15-19 and A19-07 report the two prices in the page body.)
*Fix:* after you confirm the tables, make each fee answer repeat the table in one full sentence that names the country and visa.

**A09-05 — Nothing is dated; four questions still say "2026".**
No page shows "checked on" or "updated" beside a price, fee or timing. 58 answers state a rupee amount and 84 a duration. Four questions ask about cost "in 2026" (home page, Lahore, Multan, Islamabad). The Ramadan page still says to book "around October to December 2026".
*Fix:* one line under every price or fee table: "Prices checked on <date>. Confirmed in writing before you pay." You supply the date.

**A09-06 — The Economy / Executive / VIP comparison exists only in hidden data.**
The answer to "What is the difference between Economy, Executive and VIP?" (with hotel distance bands) is in the hidden data of `/umrah-packages` and on no visible page. It also calls VIP "five-star, Haram-view", which the VIP page declines to promise.
*Fix:* you confirm what is true per tier; publish one visible comparison table. Publish nothing you have not confirmed.

### Low

**A09-07 — Steps are never a real numbered list.**
No page uses one. The Umrah visa steps are written inside a sentence: "To apply: (1) send your documents on WhatsApp; (2) we file… (3) your e-visa is delivered…".
*Fix:* mark them as a numbered list under "How do I apply for an Umrah visa from Pakistan?". The look can stay the same.

## What needs your confirmation before anyone writes it

**A09-08 (High) — Umrah visa, health and season rules are stated as current, with no date or source.**

The site says: stay "up to 90 days"; visa fees for 14, 30 and 90 days; meningitis vaccine ten days before arrival plus a polio certificate; "no direct self-service application" for Pakistanis.

Public pages read on 3 December 2026 say (I have **not** checked these with an official source):
- The Umrah entry visa must be used within 30 days of issue; the stay after arrival remains up to 90 days (Wego, updated 8 Sep 2026).
- This season: last visa issue 9 March 2027, last entry 23 March 2027, last exit 7 April 2027 (same source).
- Hajj and Umrah travellers must carry a NADRA-linked digital vaccination certificate from 14 September 2026 (Express Tribune, 12 Sep 2026).

The site mentions none of these. I am not proposing any new figure. Please confirm each rule and the date you checked it; then it goes on the site as a dated sentence with its source.

## What I recommend

**A09-10 — One answer-block pattern on the 12 pages that match what people ask.**

Today only five headings on the whole site are real customer questions. Use this block wherever a page answers one:

1. **Heading** = the question in the customer's words, naming the subject.
2. **Answer** = 40 to 60 words, full sentences, the figure or yes/no first. It must make sense when read alone.
3. **Detail** = a table (prices, comparisons), a numbered list (steps) or bullets (documents).
4. **"Checked on <date>"** and the source for any official rule.
5. **One link** or WhatsApp button.

### Worked example 1 — the Umrah visa guide

Built only from text already in `guides/umrah-visa-requirements-pakistan/index.html` and the site's standard timing sentence.

*Today, first screen:* "Umrah Visa Requirements for Pakistanis — What is actually needed, and what is not". Then "01 The documents".

*Proposed:*

> **What documents do Pakistanis need for an Umrah visa?**
>
> You need a machine-readable passport valid six months beyond travel, a white-background photo, proof of meningococcal ACWY and polio vaccination, and confirmed hotel and return flights. The visa is electronic — there is no consulate interview, so anyone offering to arrange one is a warning sign.
>
> - Machine-readable passport, valid at least six months beyond travel
> - Recent white-background photograph
> - Proof of meningococcal ACWY vaccination
> - Polio vaccination certificate (required for travellers from Pakistan)
> - Confirmed hotel and return flight bookings
>
> **How long does an Umrah visa take?**
>
> Typically 3–7 working days once documents are complete. Delays come from document mismatches — a name spelled differently on the passport and the vaccination card is the classic one — so send clear scans and let us check them before filing.
>
> *Checked on: (date from the owner)*

The answer paragraph is 46 words and is the summary that already sits hidden in the file. The mahram sentence is left out until A09-02 is settled. The document list must match the visa page (today it does not).

### Worked example 2 — the Dubai (UAE) visa page

Built only from the fee table and notes already in `visas/uae/index.html`. To be used only after you confirm the table is the current price.

*Today:* heading "United Arab Emirates visa fees." → table (PKR 27,000 …) → a paragraph and a question block that say "approx PKR 20,000–32,000".

*Proposed:*

> **How much is a Dubai (UAE) visit visa from Pakistan?**
>
> A 30-day single-entry UAE visit visa for an adult is PKR 27,000, and a 60-day single-entry visa is PKR 40,000. Multiple-entry visas are PKR 44,000 (30 days) and PKR 61,000 (60 days). A child applying with parents is PKR 10,000 (30 days) or PKR 15,000 (60 days). The visa fee is non-refundable in case of rejection.
>
> (the existing fee table stays here)
>
> *Fees checked on: (date from the owner). Confirmed in writing before we file.*
>
> **How long does a Dubai visa take for Pakistani passport holders?**
>
> 3–5 working days for a 30- or 60-day visit visa, with express 24–48h processing available. Processing time is not guaranteed; we confirm the current timeline when your file is prepared.

One price, stated once, in a sentence that still makes sense when an assistant reads it out.

**A09-09 — Do not spend more effort on FAQ or HowTo markup.** See the next section.

## What FAQ, HowTo and other markup can and cannot earn in Google today

Read on 2 December 2026 from Google's own documentation-updates page and Search Central guides.

- **FAQ data:** Google stopped showing the FAQ display for **all** sites on 7 May 2026 and removed its documentation on 15 June 2026. (From September 2023 it was already limited to well-known government and health sites.) The 300 marked-up questions on this site cannot earn extra space in Google results.
- **HowTo data:** display removed in September 2023. The one HowTo block on the site earns nothing visible.
- **AI answers in Google:** Google says structured data "isn't required for generative AI search, and there's no special schema.org markup you need to add". The page must be indexed and able to show a normal snippet.
- **Featured snippets and "People also ask":** there is no markup for these. Google chooses a visible passage. Nothing can guarantee it.
- **llms.txt:** Google says it has no effect on Google Search, good or bad. Not needed.
- **Speakable:** a beta for news read aloud to English-language Google Assistant users. Not relevant here.
- **Still useful:** product data with a price, breadcrumb data and business data (Agents 07 and 13 cover these).
- **Other engines** (ChatGPT, Perplexity, Bing): what they do with this data is not documented by them, and I did not measure it.

**So:** keep existing FAQ data only where it repeats the visible text word for word. Do not add more as a goal. Where it describes questions the visitor cannot see (16 pages, A07-10), show the questions on the page.

## Question map

How people phrase the question (from page titles returned by web searches on 3 December 2026) → where the site answers it today → how good the answer is → what to do.

1. **How much does Umrah cost from Pakistan? / Umrah ka kharcha kitna hai?** → `/umrah-cost-from-pakistan` → **Good.** Answer first, tables, Roman Urdu. → Add a "checked on" date.
2. **What is the Umrah visa fee for Pakistanis?** → `/visas/saudi-arabia-umrah`, `/umrah-visa-assistance` → **Fair.** Three fees, no explanation of what each buys, no date. → You confirm (A09-08).
3. **How do I apply for an Umrah visa? Can I apply without an agent?** → `/umrah-visa-assistance` → **Good**, but steps are inside a sentence. → Numbered list (A09-07).
4. **What documents do I need for an Umrah visa?** → four pages → **Mixed.** Three different lists; the guide hides its answer. → One list everywhere (A09-01, A09-02).
5. **How long does an Umrah visa take?** → 21 pages → **Good.** Same wording everywhere. → Add date.
6. **Can a woman perform Umrah without a mahram?** → asked on `/umrah-visa-assistance` → **Poor.** Not answered; guides disagree. → A09-02.
7. **When is Ramadan 2027? How much is a Ramadan Umrah package?** → `/ramadan-umrah-packages-2027` → **Good.** → Copy dates to the FAQ page; update booking advice.
8. **Can I still book Ramadan 2027 Umrah now?** → nowhere → **Gap.**
9. **When does the Umrah season end? Last date to travel?** → nowhere → **Gap.**
10. **How long is an Umrah visa valid? How long can I stay?** → "Up to 90 days" on 8 pages → **Unconfirmed.** → A09-08.
11. **Which vaccinations and certificate do I need?** → `/guides/umrah-health-and-vaccinations` → **Fair** on vaccines, silent on certificate. → A09-08.
12. **How much is a Dubai visa from Pakistan? How long does it take?** → `/visas/uae` → **Fair.** Clear table; question block contradicts it; "Dubai" missing from headings. → A09-04.
13. **Turkey / UK / Schengen visa fee, documents, time** → `/visas/<country>` → **Fair.** Same issues as Dubai. → A09-04.
14. **How do I perform Umrah step by step?** → `/guides/how-to-perform-umrah` → **Good structure**, slogan first. → A09-01.
15. **When is the cheapest or best time for Umrah?** → `/guides/best-time-for-umrah` → **Weak.** 208 words, questions hidden. → A09-01.
16. **What is the difference between Economy, Executive and VIP?** → hidden data only → **Not visible.** → A09-06.
17. **How much does Hajj cost from Pakistan in 2027?** → `/hajj-packages` → **Best on the site.** One deadline has passed (A08-04).
18. **How much is an Umrah package from Lahore / Karachi / Islamabad?** → 12 city pages → **Good.** Three say "in 2026". → A09-05.
19. **Is MavensFLY a registered, genuine agency?** → `/travel-agency-in-lahore`, `/faqs` → **Weak.** "Yes", with no number to check (A01-11).

## Opportunities

**A09-11 — Answer this season's questions on existing pages** (after you confirm the facts): when the Umrah season ends, what vaccination proof is needed, whether Ramadan 2027 can still be booked, the mahram answer, and "Dubai visa" by name. Add Roman Urdu versions of the five most asked questions beside "Umrah ka kharcha kitna hai?". This is the small first step toward the Urdu pages colleague A19-12 proposes.

## What I could not check, and what you would need to provide

- **Which questions really bring visitors,** and whether any page appears in an answer box or AI summary: needs Google Search Console (not connected).
- **Google Pakistan and its "People also ask" boxes:** my search tool is US-based. Question wordings come from the titles of pages it returned.
- **Search volumes:** not measured; needs a keyword tool or Search Console.
- **How ChatGPT, Perplexity, Gemini or voice assistants answer today:** not tested. Results differ by user and day.
- **Whether the rules the site states are correct today:** only you or an official source can confirm. I compared with public news and travel pages only.
- **Urdu-script searches:** not researched.

## Questions for the owner

1. Mahram: what does your office tell a woman under 45 today who wants to go for Umrah without a mahram? When did you last check?
2. Umrah visa: after it is issued, how many days does the pilgrim have to enter Saudi Arabia, and how long can they stay? What do the 14-, 30- and 90-day fees (PKR 32,000 / 38,000 / 55,000) each buy?
3. Vaccination: what proof are airlines asking your customers for at Lahore, Karachi and Islamabad this month?
4. Season: what are the last dates to get a visa, to enter and to leave this season?
5. Ramadan 2027: can a customer still book in December, and for which ten-day period?
6. Tiers: what hotel distance, hotel class and meals will you state publicly for Economy, Executive and VIP?
7. Visa fees: is the fee table on each visa page the current price?
8. When were the Umrah prices last reviewed, and who will keep the "Prices checked on" date up to date?
9. Is there a registration or licence number customers can check?

---
Data file: `docs/enterprise-audit/agents/09-aeo.json` (11 issues, question map, markup statement). Scratch work: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/09` (`struct.py`, `struct.json`, `faq_rows.json`, `gen.py`, saved Google pages in `web/`).
