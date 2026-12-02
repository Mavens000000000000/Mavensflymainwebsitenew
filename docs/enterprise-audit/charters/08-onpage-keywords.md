# Charter — Agent 08: On-page SEO & Keyword Strategy

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: is every page aimed at one clear search need, and does the site have a
page for every search need worth winning?

Examine
- Every indexable page's title, description, H1, H2s, first paragraph and word count
  (`inventory.json`, `main_text.json`).
- Overlap: `inventory.json` → `summary.near_duplicates_ge_0_5`, the twelve
  `/travel-agency-in-<city>` pages, the twelve `/umrah-packages/<city>` pages, the six
  duration pages, `/umrah-packages` against `/services/umrah-packages`,
  `/visas/<country>` against `/apply-visa/<country>`. Which pages compete for the same
  query?
- Year and season: titles and copy that say 2026 in December 2026; Ramadan 2027 and Hajj
  2027 pages.
- Real search results: for 12 to 15 priority queries a Pakistani customer would type (for
  example Umrah packages from Lahore, Umrah package price Pakistan 2027, Ramadan Umrah
  package 2027, Dubai visa from Pakistan, travel agency in Lahore), run a web search and
  record the date, who appears, what kind of page wins, and whether mavensflytravel.com
  appears in what you saw. This is an observation, not a rank tracker; say so.

Deliver
- A keyword-to-page map covering every indexable page: URL, primary search need, intent
  (know / compare / buy / local), current title, verdict, recommended title, H1 and
  description. Put the full table in your `.md` report.
- For each priority keyword: intent, target page, current position if you could observe
  it (otherwise "not measured"), search volume and difficulty only if a source you can
  name states them (otherwise "not reliably available"), the recommended optimisation and
  the business value.
- Cannibalisation groups and what to do with each (merge, differentiate, redirect,
  canonical).
- Missing pages worth creating, in priority order, with the search need each serves.
- No keyword stuffing, no doorway pages, no mass-produced pages.

## Your paths

- Report: `docs/enterprise-audit/agents/08-onpage-keywords.md`
- Data: `docs/enterprise-audit/agents/08-onpage-keywords.json` (agent id `08`, issue ids `A08-01`, `A08-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/08`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/08-onpage-keywords.json`
