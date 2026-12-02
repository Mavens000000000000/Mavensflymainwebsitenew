# Charter — Agent 12: Google Search & Indexing

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: what stands between this site and being fully and correctly indexed by
Google, and what should the owner do in Search Console this week?

You have no Search Console access. **You may not state that any page is or is not
indexed.** A `site:` web search is weak, incomplete evidence; if you use it, label it as
that, give the date and the exact query.

Examine
- Indexability signals for every page family from `inventory.json` and `live.json`:
  status, canonical, robots, sitemap membership, inbound links, duplication.
- Things that confuse Google about which URL or host is the real one: the three other
  hosts in `evidence/LIVE.md`, URL variants that all return 200, redirects that pass
  through `http://`.
- Verification: is there a Google or Bing verification tag in the HTML? (There may be DNS
  verification you cannot see.)
- Which rich results the site could legitimately qualify for today, by template, from
  current Google documentation, and what is missing for each.
- Quality signals Google's own guidance stresses for this kind of site (money and travel
  decisions): who is behind the site, policies, contact details, accuracy, original
  content, thin or near-duplicate pages, pages made for search engines.
- If you run web searches for the brand and for `site:mavensflytravel.com`, record
  exactly what appeared.

Deliver
- An indexing risk register by page family.
- A step-by-step Search Console checklist the owner can follow on a phone: what to open,
  what to check, what a good and a bad result looks like, what to send back to us.
- A seven-day indexing sprint: what to fix first, what to submit, what to watch.
- An honest statement of what can and cannot move within seven days. Never promise a
  ranking.

## Your paths

- Report: `docs/enterprise-audit/agents/12-google-indexing.md`
- Data: `docs/enterprise-audit/agents/12-google-indexing.json` (agent id `12`, issue ids `A12-01`, `A12-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/12`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/12-google-indexing.json`
