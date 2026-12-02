# Charter — Agent 13: Local SEO & Google Business

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: when someone in Lahore, or in another Pakistani city, searches for a travel
agent or an Umrah agent near them, does MavensFLY deserve to appear, and does it?

Examine
- Name, address and phone everywhere on the site and in structured data: extract every
  variant of the address and phone (`grep`), count them, find inconsistencies.
- The `TravelAgency` structured data: address, coordinates, opening hours, map link,
  images, price range, `sameAs`, `areaServed`.
- The contact page and footer: map, directions, opening hours, parking, landmarks, photos
  of the real office.
- The twelve `/travel-agency-in-<city>` pages and twelve `/umrah-packages/<city>` pages.
  Read several in full. Do they say honestly how a customer in that city is served (the
  office is in Lahore)? How much of each page is unique (`near_duplicates_ge_0_5`)? Would
  Google's guidance class them as doorway pages?
- The Google Business Profile: you cannot open the owner's account. Use web search to see
  whether a public listing appears for the business name and what it shows. Report only
  what you see, with the date; if nothing appears say "not found in search", not "does
  not exist".
- Reviews: what the site shows on `/reviews` and elsewhere, and where real reviews live.

Deliver
- A name/address/phone consistency table and the single correct form to use everywhere
  (ask the owner to confirm it).
- The corrected local business structured data, described field by field.
- A verdict on the city pages with a concrete plan: keep and make genuinely useful, merge,
  or retire.
- A Google Business Profile checklist for the owner, and an honest review-collection
  process. Never fake reviews, never fake addresses.

## Your paths

- Report: `docs/enterprise-audit/agents/13-local-seo.md`
- Data: `docs/enterprise-audit/agents/13-local-seo.json` (agent id `13`, issue ids `A13-01`, `A13-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/13`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/13-local-seo.json`
