# Charter — Agent 10: Generative Engine Optimization

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: when an AI system writes an answer about Umrah from Pakistan or about
travel agencies in Lahore, would it know MavensFLY exists, describe it correctly, and
have a reason to cite it?

Examine
- Entity clarity: is there one consistent statement of who the company is (name, what it
  does, where, since when, registration, people) on `/about`, the home page, the footer
  and the `TravelAgency` structured data? Do they agree?
- Evidence of first-hand expertise on the guides and cost pages: author, date published
  and updated, sources linked (official Saudi and Pakistani sources), original detail,
  original photographs. Count how many guides have each.
- Citable material: dated price tables, checklists, comparisons, definitions, statistics
  with a source. Count them. Unsupported superlatives count against.
- The brand's footprint outside its own site: web search for the brand name and phone
  number; list the kinds of places it appears (social profiles, directories, maps, review
  sites, news). Report only what you see, with the date. Do not create anything.
- Consistency between structured data and visible content.

Deliver
- What a generative engine can and cannot learn about MavensFLY today.
- The specific on-site changes that raise the chance of being cited: entity page, author
  and date lines, sources, data tables, a facts page. Describe each concretely.
- Legitimate off-site steps the owner can take himself.
- Never recommend fake reviews, paid mentions passed off as editorial, invented
  statistics or misleading markup.

## Your paths

- Report: `docs/enterprise-audit/agents/10-geo.md`
- Data: `docs/enterprise-audit/agents/10-geo.json` (agent id `10`, issue ids `A10-01`, `A10-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/10`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/10-geo.json`
