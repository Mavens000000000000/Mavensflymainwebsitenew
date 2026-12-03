# Agent 11 — AI search readiness (ChatGPT, Gemini, Copilot, Perplexity, Claude)

Audit date: 3 December 2026. Data file: `11-ai-readiness.json` (8 issues, checker prints OK).

## The short answer

**AI crawlers can reach your site and read all of it. That part is done well; keep it.**

What holds you back is not access. It is that machines find **more than one version of your facts**:

1. An older copy of the site is still served on the staff address. It welcomes AI crawlers by name and gives a different Dubai visa fee (A11-01).
2. No page tells a machine when it last changed. All 167 pages carry the same date stamp (A11-02).
3. Visa fees exist as data only in sentences, and on 11 country pages that sentence disagrees with the page's own table (A11-05, with A09-04).

One layer I could not see: the AI-crawler switches in your Cloudflare account (A11-03). Nothing counts AI visits or citations yet (A11-06).

`llms.txt` is not worth priority. Google says it ignores it. No other provider says it reads it (A11-04).

## What I looked at

- `robots.txt` as served, rule by rule, against the crawler pages of OpenAI, Anthropic and Perplexity (read 3 Dec 2026).
- What crawlers receive: the evidence pack (Googlebot, Bingbot, GPTBot, ClaudeBot, PerplexityBot) plus 12 more crawler names, one request each to the live Dubai visa page.
- Reading without scripts: 20 key pages on the local copy with scripts off and on, compared line by line. Word counts for all 167 pages.
- The hidden data ("structured data") of every template, and every typed price against the visible page.
- Freshness: the date header of 167 live pages, sitemap dates, dates in hidden data.
- The copy on `admin.mavensflytravel.com`: two pages fetched and compared with the real ones.
- `llms.txt`: the live "not found", the stored file, and what Google, OpenAI, Anthropic and Perplexity publish about it.
- Bing's 2025 and 2026 posts on AI search.

## What is working (keep it)

- **Every AI crawler name I tested gets the full page.** 17 names in all, status 200, identical bytes. The served `robots.txt` equals the file in the repository; Cloudflare adds nothing to it today.
- **The site reads the same with scripts switched off.** 17 of 20 pages were identical line for line. AI crawlers fetch the HTML and do not run scripts, so this is your most valuable property. Do not move content into scripts.
- **FAQ answers are in the HTML** even though they are folded shut on screen (24 panels, about 790 words).
- **Every typed price in the hidden data matches a price shown on the same page** (0 mismatches across all pages).
- **Prices and visa fees are in real tables.** All 20 visa country pages have a fee table.
- **Phone and WhatsApp are plain links on every page**, so an assistant can hand a customer straight to you.
- **Pages are small and fast** (27–31 KB, first byte in under half a second) and the server answers "not changed" correctly.
- **Nothing restricts quoting**: no page limits snippets.

### robots.txt, rule by rule

| Crawler | Whose, and what for (provider's own description) | Your rule | Receives the page? |
|---|---|---|---|
| OAI-SearchBot | OpenAI, ChatGPT search index | Allowed by name | Yes (tested) |
| ChatGPT-User | OpenAI, fetch when a user asks | Allowed by name | Yes (tested) |
| GPTBot | OpenAI, **training** | Allowed by name | Yes |
| PerplexityBot | Perplexity search index | Allowed by name | Yes |
| Perplexity-User | Perplexity, fetch when a user asks | Allowed by name | Yes (tested) |
| ClaudeBot | Anthropic, **training** | Allowed by name | Yes |
| Claude-User | Anthropic, fetch when a user asks | Allowed by name | Yes (tested) |
| Claude-SearchBot | Anthropic search index | Not named; allowed by the general rule | Yes (tested) |
| Google-Extended | Google, use in Gemini models | Allowed by name | Not a fetching crawler |
| Googlebot, Bingbot | Google and Bing search (feed AI Overviews, Copilot, ChatGPT search) | Allowed | Yes |
| Applebot, DuckAssistBot, Meta's user fetcher | Search and user requests | Not named; allowed by the general rule | Yes (tested) |
| CCBot, meta-externalagent, Applebot-Extended, Amazonbot, Bytespider, Diffbot, cohere-ai, MistralAI-Training, GoogleOther | Mostly training | Blocked in robots.txt | The server still answers 200 (four of these tested); the block relies on the crawler obeying the file |

The file's headings do not match this table: see A11-08.

## Readiness scorecard by page type

| Page type | Reach | Readable without scripts | Facts as data | Fresh date |
|---|---|---|---|---|
| Home | Good | Good (identical) | Fair: business + 3 questions | Weak |
| Umrah hub | Good | Good (script removes 3 "Book now") | Good: 3 typed prices | Weak |
| Package pages (10) | Good | Good | Good for price; length is a sentence | Weak |
| Umrah city / length pages (20) | Good | Good | Fair; 12 declare a local agency (A07-11) | Weak |
| Visa hub | Good | Good (20 cards; scripts make 40) | **Weak: "confirmed on enquiry" × 19** | Weak |
| Visa country pages (20) | Good | Good | Fair: real fee table; data sentence disagrees on 11 | Weak |
| Visa application forms (19) | Open, should not be (A07-03) | Form steps only | n/a | n/a |
| Guides (26) | Good | Good | Fair: article block, no author | Weak: one shared date |
| Destinations (20) | Good | Good | Weak: name and one line | Weak |
| Tours, flights, hotels, transport, group tickets | Good | Good | Fair: visible tables only | Weak |
| "Travel agency in <city>" (12) | Good | Good | Misleading local-agency data (A07-11) | Weak |
| FAQ page | Good | Good (all 24 answers in HTML) | Good | Weak |
| About, Contact | Good | Good | Fair: no hours, email, map point | n/a |
| Tools (track, plan, account, booking) | Good | Static text only | n/a | n/a |

Reading it: the first two columns are strong everywhere. The last column is weak everywhere. That is the pattern to fix.

## What is wrong (verified)

**A11-01 · Medium · An older copy of the site on the staff address invites AI crawlers and states a different visa fee.**
`admin.mavensflytravel.com/visas/uae` answers with full readable text. Its robots.txt is identical to the public one, so it welcomes GPTBot, ClaudeBot and the rest by name. 49 of its 50 links stay on the staff address. The real Dubai page shows PKR 27,000 and PKR 40,000 in its fee table; the copy has neither figure. The copy even looks newer to a machine (2 Dec against 28 Nov). Fix: the redirect already specified in A07-08, plus a "keep out" robots.txt on the staff host.

**A11-02 · Medium · No page tells a machine when it last changed.**
All 167 pages return the same header date, the moment the site was published. The sitemap dates are older than the pages (A07-06). Only the 26 guides carry a date in data, and all 26 show the same one. Bing says the sitemap date "remains a key signal" for AI search and warns against stamping every page with one date. Fix: one small publish script that writes each page's real last-change date into the sitemap and the hidden data.

**A11-08 · Low · robots.txt is sorted into "answer engines" and "training", but GPTBot and ClaudeBot are on the wrong side by their owners' own words.**
Nothing is blocked that should be open. But OpenAI, Anthropic and Google may train on your pages while Meta, Apple, Amazon and Common Crawl may not, and the file presents this as "answers yes, training no". Re-group it into three plain headings (search, user request, training) and make one decision for the training group (A10-07). Name Claude-SearchBot.

## What I recommend

**A11-05 · Low · Only package prices exist as data.**
Visa fees, processing times and trip lengths are sentences. Fix the visible page first (one fee per visa, A09-04). Then, when prices move to one file (A05-03), generate the table, the FAQ sentence and a typed price from it. Honest limit: Google says structured data "isn't required" for AI answers; the gain is uncertain.

**A11-04 · Low · llms.txt and five other fashionable tasks: last or never.**
See the list below. If you do want llms.txt back, the stored copy must be corrected first: it gives Ramadan 2027 as 18 February–19 March, while your website says 8 February–9 March. It also repeats instalment prices, which should not live in one more file.

## Worth doing, in order of my confidence that it helps

1. Redirect the old copy on the staff address (A11-01, A07-08). *High.*
2. One fee per visa on the page, then dated prices (A09-04, A19-07, A09-05, A10-05). *High. This is the text assistants lift.*
3. Check and record Cloudflare's AI settings (A11-03). *High if wrong; five minutes.*
4. True per-page dates in sitemap and data (A11-02, A07-06). *Medium-high.*
5. Bing Webmaster Tools and the IndexNow key (A12-08, A07-19, A11-06). *Medium-high. Copilot and ChatGPT search draw on Bing.*
6. One visa comparison table on `/visas` (A11-07). *Medium; useful to customers anyway.*
7. Typed visa fees from the single price file (A11-05). *Low-medium.*

## Fashionable, and not worth doing

- **llms.txt as a priority, llms-full.txt at all.** Google: it "will neither harm nor help". OpenAI, Anthropic and Perplexity do not say their crawlers read it.
- **Markdown copies of pages for AI.** Google names Markdown among the things it does not use. Your HTML is already clean.
- **More FAQ, HowTo or "speakable" markup.** No special display in Google any more (A09-09); no AI provider asks for it.
- **Bulk pages written for AI, one page per question.** The site already has near-duplicate pages (A07-13, A12-02).
- **Paid "AI submission" or "GEO indexing" services.** There is nothing to submit to at ChatGPT, Claude or Perplexity. Bing's free IndexNow is the only real channel.
- **Editing robots.txt again to chase new crawler names.** The general rule already admits unnamed crawlers.

## Opportunities

**A11-07 · One visa table on `/visas`.** The hub tells machines "requirements, fees and processing time confirmed on enquiry" 19 times. Yet all 20 country pages already print a fee and a processing time. One table (country, visa type, fee from, processing time, date checked) is the easiest thing for an assistant to lift and credit. Needs your confirmation of the figures first.

**A11-06 · Start counting.** Three free sources: Bing Webmaster Tools' "AI Performance" report (citations in Copilot and Bing AI answers, announced February 2026), Cloudflare's AI crawler report, and, once Analytics is connected, visits arriving from chatgpt.com, perplexity.ai, copilot.microsoft.com, gemini.google.com and claude.ai.

## What I could not check, and what you would need to provide

- **Cloudflare's AI-crawler settings** (A11-03). My test requests used the crawlers' names from a data-centre address. Cloudflare may treat the genuine crawlers differently. Two screenshots from your Cloudflare account settle it. The note your robots.txt points to for this, `ROBOTS-CLOUDFLARE-FIX.md`, is in neither repository.
- **Which AI crawlers really visit, and how often.** No server logs. Cloudflare's report would show it.
- **Whether Bing has your pages.** My one public check returned unrelated results and proves nothing. Bing Webmaster Tools would show it.
- **What the assistants say about MavensFLY today.** Not tested here; A10-11 gives you eight questions to ask them.
- **Google AI Overviews in Pakistan.** Cannot be viewed from this location.

## Questions for the owner

1. In Cloudflare, what are the AI bot settings today, and is the managed robots.txt switch off? (Two screenshots.)
2. Do you want your pages used to train AI models? Today it is yes for OpenAI, Anthropic and Google and no for Meta, Apple, Amazon and Common Crawl. Either answer is fine; it should be one decision.
3. Do you want llms.txt back at all? My advice: last or never; if yes, without prices and with the Ramadan dates corrected.
4. Are the visa fees printed on the 20 country pages current, and may they be shown together in one table?
5. Will you set up Bing Webmaster Tools (about ten minutes) so AI citations can be counted?

## Sources read on 3 December 2026

- Google, "AI features and your website": developers.google.com/search/docs/appearance/ai-features
- OpenAI crawler page: developers.openai.com/api/docs/bots
- Anthropic crawler article: support.claude.com/en/articles/8896518
- Perplexity crawler page: docs.perplexity.ai/guides/bots
- Bing Webmaster Blog, 31 July 2025, "Keeping Content Discoverable with Sitemaps in AI Powered Search"
- Bing Webmaster Blog, 10 February 2026, "Introducing AI Performance in Bing Webmaster Tools Public Preview"
- Cloudflare change log, 1 July 2026, "AI traffic options"
- Found by search, not checked in depth: Vercel / MERJ "The rise of the AI crawler" (Dec 2024); Ahrefs llms.txt study
