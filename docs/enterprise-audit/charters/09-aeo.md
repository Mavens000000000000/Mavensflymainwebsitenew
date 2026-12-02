# Charter — Agent 09: Answer Engine Optimization

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: when someone asks a question that MavensFLY can answer, is the answer on
the site in a form an answer box, a voice assistant or an AI summary can lift cleanly?

Examine
- Every question-and-answer block on the site: `/faqs`, FAQ sections on other pages, the
  `FAQPage` structured data (`inventory.json` → `pages[...].jsonld`). Does the markup
  match the visible text word for word? Are answers direct, complete and dated?
- Guides (`guides/*`), cost pages, visa pages: is the direct answer in the first 40 to 60
  words under a question-shaped heading? Are steps numbered, are comparisons in tables,
  are fees and timings stated with a date?
- The questions people actually ask: use web search to collect real question phrasings
  for the main topics (Umrah cost, Umrah visa for Pakistanis, documents, timings, Ramadan
  Umrah, visa requirements per country). Map each to the page that answers it, or to a gap.
- Facts that must not be stated without the owner confirming them: prices, visa fees,
  processing times, policies. Flag them `needs-owner-data`; never write a new figure.

Deliver
- A question map: question, page that answers it today, quality of the answer, fix.
- The answer-block pattern you recommend, with two worked examples rewritten from existing
  page text only.
- An accurate statement of what FAQ, HowTo and other markup can and cannot earn in Google
  today (check current public documentation; do not promise rich results).

## Your paths

- Report: `docs/enterprise-audit/agents/09-aeo.md`
- Data: `docs/enterprise-audit/agents/09-aeo.json` (agent id `09`, issue ids `A09-01`, `A09-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/09`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/09-aeo.json`
